// Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
import AppKit

enum HomebrewSetupState: Equatable {
    case checking, missing, preparing
    case downloading(received: Int64, total: Int64?)
    case verifying, awaitingInstaller
    case available(executable: URL, version: String)
    case failed(message: String)
}

@MainActor final class HomebrewSetupController: NSObject {
    static let didChange = Notification.Name("fr.squamifer.Update.homebrewSetupChanged")
    static let shared = HomebrewSetupController(checker: HomebrewAvailabilityChecker(), packages: HomebrewPackageService(), defaults: .standard,
        openInstaller: { url in
            let configuration = NSWorkspace.OpenConfiguration(); configuration.activates = true
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                NSWorkspace.shared.open([url], withApplicationAt: URL(fileURLWithPath: "/System/Library/CoreServices/Installer.app"), configuration: configuration) { application, error in
                    if let error { continuation.resume(throwing: error) }
                    else if application != nil { continuation.resume() }
                    else { continuation.resume(throwing: CocoaError(.executableLoad)) }
                }
            }
        }, becameAvailable: {
            await HomebrewProvider.shared.invalidateInventory()
            UpdateCheckCoordinator.shared.providerCapabilitiesDidChange()
        })

    private let checker: any HomebrewAvailabilityChecking
    private let packages: any HomebrewPackagePreparing
    private let defaults: UserDefaults
    private let openInstaller: @MainActor (URL) async throws -> Void
    private let becameAvailable: @MainActor () async -> Void
    private var availabilityTask: Task<Void, Never>?
    private var attemptTask: Task<Void, Never>?
    private var attemptID: UUID?
    private var availability: HomebrewAvailability?
    private var notifiedAvailability = false
    private var started = false
    private(set) var state: HomebrewSetupState = .checking { didSet { changed() } }
    private(set) var suggestionHidden: Bool

    init(checker: any HomebrewAvailabilityChecking, packages: any HomebrewPackagePreparing, defaults: UserDefaults,
         openInstaller: @escaping @MainActor (URL) async throws -> Void, becameAvailable: @escaping @MainActor () async -> Void) {
        self.checker = checker; self.packages = packages; self.defaults = defaults
        self.openInstaller = openInstaller; self.becameAvailable = becameAvailable
        suggestionHidden = defaults.bool(forKey: "HomebrewSuggestionHidden")
        super.init()
    }
    deinit { attemptTask?.cancel(); availabilityTask?.cancel() }

    /// Explicit lifecycle entry point; initialization alone has no filesystem or process side effects.
    func start() {
        guard !started else { return }; started = true
        Task { [weak self, packages] in
            if let service = packages as? HomebrewPackageService { try? await service.cleanup() }
            await self?.refreshAvailability()
        }
    }
    var canCancel: Bool {
        switch state { case .preparing, .downloading, .verifying: return true; default: return false }
    }
    var canInstall: Bool { attemptTask == nil && availability == .missing }
    var showSuggestion: Bool {
        guard !suggestionHidden else { return false }
        switch state { case .checking, .available: return false; default: return true }
    }
    func setSuggestionHidden(_ hidden: Bool) {
        suggestionHidden = hidden; defaults.set(hidden, forKey: "HomebrewSuggestionHidden"); changed()
    }
    private func changed() { NotificationCenter.default.post(name: Self.didChange, object: self) }

    func refreshAvailability() async {
        if let availabilityTask { await availabilityTask.value; return }
        let work = Task { [weak self, checker] in
            let result = await checker.check()
            guard let self, !Task.isCancelled else { return }
            await self.apply(result)
        }
        availabilityTask = work
        await work.value
        availabilityTask = nil
    }
    private func apply(_ result: HomebrewAvailability) async {
        availability = result
        switch result {
        case .ready(let url, let version):
            invalidateAttempt()
            state = .available(executable: url, version: version)
            if !notifiedAvailability { notifiedAvailability = true; await becameAvailable() }
        case .unusable(_, let reason):
            invalidateAttempt()
            state = .failed(message: reason)
        case .missing:
            switch state {
            case .preparing, .downloading, .verifying, .awaitingInstaller, .failed: break
            default: state = .missing
            }
        }
    }

    func install() {
        guard attemptTask == nil else { return }
        if case .ready = availability { return }
        if case .unusable = availability { return }
        let id = UUID(); attemptID = id; state = .preparing
        attemptTask = Task { [weak self, packages] in
            guard let self else { return }
            var prepared: PreparedHomebrewPackage?
            var handedOff = false
            var opening = false
            defer { if self.attemptID == id { self.attemptID = nil; self.attemptTask = nil; self.changed() } }
            do {
                await self.refreshAvailability()
                guard self.attemptID == id, self.availability == .missing else { return }
                try Task.checkCancellation()
                let package = try await packages.prepare { [weak self] progress in
                    Task { @MainActor in
                        guard let self, self.attemptID == id, !self.isAwaitingInstaller else { return }
                        switch progress {
                        case .downloading(let received, let total): self.state = .downloading(received: received, total: total)
                        case .verifying: self.state = .verifying
                        }
                    }
                }
                prepared = package
                guard self.attemptID == id else { await packages.discard(package); return }
                // Catch an external installation even if no activation event was delivered.
                await self.refreshAvailability()
                guard self.attemptID == id, self.availability == .missing else { await packages.discard(package); return }
                self.state = .verifying
                try await packages.validateForOpening(package)
                try Task.checkCancellation()
                guard self.attemptID == id else { await packages.discard(package); return }
                // From this synchronous point onward there is no promised cancellation of Installer.
                opening = true; self.state = .awaitingInstaller
                try await self.openInstaller(package.fileURL)
                handedOff = true
            } catch {
                if self.attemptID == id {
                    self.attemptID = nil; self.attemptTask = nil
                    if error is CancellationError { self.state = .missing }
                    else if opening { self.state = .failed(message: NSLocalizedString("BrewSetupOpenFailed", comment: "Could not open macOS Installer")) }
                    else if let error = error as? HomebrewSetupError { self.state = .failed(message: error.localizedDescription) }
                    else { self.state = .failed(message: NSLocalizedString("BrewSetupNetworkFailed", comment: "Download or network failed")) }
                }
                if let prepared, !handedOff { await packages.discard(prepared) }
            }
        }
    }
    private var isAwaitingInstaller: Bool { state == .awaitingInstaller }
    private func invalidateAttempt() { attemptID = nil; attemptTask?.cancel(); attemptTask = nil }
    func cancel() {
        guard canCancel else { return }
        invalidateAttempt()
        state = availability == .missing ? .missing : .checking
    }
}
