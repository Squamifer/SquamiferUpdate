// Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
import AppKit
import os
import Darwin

struct ManagedCask: Equatable {
    let token: String
    let version: String
    let installed: String
    let artifact: String
    let sha256: String
    let downloadURL: URL
    let outdated: Bool
    let quitIdentifiers: [String]

    static func validToken(_ token: String) -> Bool {
        token.range(of: "^[a-z0-9][a-z0-9+@._-]{0,127}$", options: .regularExpression) != nil
    }
    static func numericVersion(_ value: String) -> Bool {
        value.count <= 128 && value.range(of: "^[0-9]+(?:\\.[0-9]+)*(?:,[0-9]+(?:\\.[0-9]+)*)?$", options: .regularExpression) != nil
    }
    static func decode(_ data: Data) throws -> [ManagedCask] {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any], let casks = root["casks"] as? [[String: Any]] else { throw HomebrewError.invalidMetadata }
        return casks.compactMap { cask in
            guard let token = cask["token"] as? String, validToken(token),
                  cask["tap"] as? String == "homebrew/cask",
                  let version = cask["version"] as? String, numericVersion(version),
                  let installed = cask["installed"] as? String, numericVersion(installed),
                  let hash = cask["sha256"] as? String, hash.range(of: "^[a-fA-F0-9]{64}$", options: .regularExpression) != nil,
                  let address = cask["url"] as? String, let url = URL(string: address), NetworkPolicy.isHTTPS(url),
                  cask["disabled"] as? Bool == false, cask["pinned"] as? Bool == false,
                  let outdated = cask["outdated"] as? Bool,
                  let artifacts = cask["artifacts"] as? [[String: Any]] else { return nil }
            guard let dependencies = cask["depends_on"] as? [String: Any], Set(dependencies.keys).isSubset(of: ["macos"]) else { return nil }
            var apps: [String] = []
            var quitIdentifiers: [String] = []
            for item in artifacts {
                guard Set(item.keys).isSubset(of: ["app", "zap", "uninstall"]) else { return nil }
                guard item.count == 1 else { return nil }
                if let value = item["uninstall"] {
                    guard let uninstall = value as? [[String: Any]], uninstall.allSatisfy({ Set($0.keys).isSubset(of: ["quit"]) }) else { return nil }
                    for step in uninstall {
                        if let id = step["quit"] as? String { quitIdentifiers.append(id) }
                        else if let ids = step["quit"] as? [String] { quitIdentifiers += ids }
                        else { return nil }
                    }
                }
                if let value = item["app"] {
                    guard let app = value as? [Any], app.count == 1, let path = app.first as? String else { return nil }
                    apps.append(path)
                }
            }
            guard apps.count == 1, let artifact = apps.first, !artifact.hasPrefix("/"),
                  !artifact.contains("\0"), !artifact.split(separator: "/").contains(where: { $0 == ".." || $0 == "." }), artifact.hasSuffix(".app") else { return nil }
            return ManagedCask(token: token, version: version, installed: installed, artifact: artifact, sha256: hash, downloadURL: url, outdated: outdated, quitIdentifiers: quitIdentifiers)
        }
    }

    /// Homebrew leaves an artifact symlink in the installed cask's version directory.
    func owns(_ bundle: App.Bundle, caskroom: URL) -> Bool {
        guard quitIdentifiers.allSatisfy({ $0 == bundle.bundleIdentifier }) else { return false }
        let receipt = caskroom.appendingPathComponent(token).appendingPathComponent(installed).appendingPathComponent(artifact)
        let root = caskroom.resolvingSymlinksInPath().standardizedFileURL.path + "/"
        guard receipt.deletingLastPathComponent().resolvingSymlinksInPath().standardizedFileURL.path.hasPrefix(root),
              (try? FileManager.default.destinationOfSymbolicLink(atPath: receipt.path)) != nil,
              receipt.resolvingSymlinksInPath().standardizedFileURL.path == bundle.fileURL.resolvingSymlinksInPath().standardizedFileURL.path else { return false }
        let known = VersionParser.parse(combinedVersionNumber: installed)
        if let version = known.versionNumber, version != bundle.version.versionNumber { return false }
        if let build = known.buildNumber, build != bundle.version.buildNumber { return false }
        return true
    }
}

struct HomebrewPlan {
    let executable: URL
    let caskroom: URL
    let cask: ManagedCask
    let app: App.Bundle
    let teamIdentifier: String
}

enum HomebrewError: LocalizedError {
    case unavailable, invalidMetadata, ownershipChanged, busy, commandFailed(Int32)
    var errorDescription: String? {
        switch self {
        case .unavailable: return NSLocalizedString("BrewUnavailable", comment: "No local Homebrew")
        case .invalidMetadata: return NSLocalizedString("BrewInvalidMetadata", comment: "Unknown cask format")
        case .ownershipChanged: return NSLocalizedString("BrewOwnershipChanged", comment: "Cask ownership changed")
        case .busy: return NSLocalizedString("BrewBusy", comment: "Another Homebrew operation is running")
        case .commandFailed(let code): return String(format: NSLocalizedString("BrewCommandFailed", comment: "Homebrew exit status"), code)
        }
    }
}

actor HomebrewProvider {
    static let shared = HomebrewProvider()
    private let executableOverride: URL?
    private let signatureCheck: @Sendable (URL) throws -> String
    init(executable: URL? = nil, signatureCheck: @escaping @Sendable (URL) throws -> String = { try InstallationValidator.teamIdentifier(at: $0) }) {
        executableOverride = executable; self.signatureCheck = signatureCheck
    }
    private var cached: (date: Date, executable: URL, caskroom: URL, casks: [ManagedCask])?
    private var loading: Task<(URL, URL, [ManagedCask]), Error>?
    private var installing = false

    nonisolated static func candidateExecutableURLs(path: String = ProcessInfo.processInfo.environment["PATH"] ?? "", configured: String? = UserDefaults.standard.string(forKey: "HomebrewExecutablePath")) -> [URL] {
        let paths = [configured].compactMap { $0 } + ["/opt/homebrew/bin/brew", "/usr/local/bin/brew"] + path.split(separator: ":").map { String($0) + "/brew" }
        var seen = Set<URL>()
        return paths.filter { $0.hasPrefix("/") }.map { URL(fileURLWithPath: $0).standardizedFileURL }.filter { seen.insert($0).inserted }
    }
    nonisolated static func discover(path: String = ProcessInfo.processInfo.environment["PATH"] ?? "", configured: String? = UserDefaults.standard.string(forKey: "HomebrewExecutablePath")) -> URL? {
        candidateExecutableURLs(path: path, configured: configured).first { url in
            guard FileManager.default.isExecutableFile(atPath: url.path),
                  let attributes = try? FileManager.default.attributesOfItem(atPath: url.resolvingSymlinksInPath().path),
                  let permissions = attributes[.posixPermissions] as? NSNumber,
                  attributes[.type] as? FileAttributeType == .typeRegular,
                  let owner = attributes[.ownerAccountID] as? NSNumber, [0, Int(getuid())].contains(owner.intValue),
                  permissions.intValue & 0o022 == 0 else { return false }
            return true
        }
    }
    nonisolated static func environment(for executable: URL) -> [String: String] {
        ["PATH": executable.deletingLastPathComponent().path + ":/usr/bin:/bin:/usr/sbin:/sbin",
         "HOME": FileManager.default.homeDirectoryForCurrentUser.path, "TMPDIR": NSTemporaryDirectory(), "LANG": "en_US.UTF-8",
         "HOMEBREW_NO_AUTO_UPDATE": "1", "HOMEBREW_NO_ANALYTICS": "1", "HOMEBREW_NO_INSTALL_CLEANUP": "1", "HOMEBREW_NO_ENV_HINTS": "1", "NONINTERACTIVE": "1"]
    }
    func snapshot(force: Bool = false) async throws -> (URL, URL, [ManagedCask]) {
        if !force, let cached, Date().timeIntervalSince(cached.date) < 30 { return (cached.executable, cached.caskroom, cached.casks) }
        if let loading { return try await loading.value }
        let work = Task { () throws -> (URL, URL, [ManagedCask]) in
            guard let executable = executableOverride ?? Self.discover() else { throw HomebrewError.unavailable }
            let env = Self.environment(for: executable)
            let location = try await CommandRunner().run(executable: executable, arguments: ["--caskroom"], environment: env)
            guard location.exitStatus == 0 else { throw HomebrewError.commandFailed(location.exitStatus) }
            let path = String(decoding: location.stdout, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            guard path.hasPrefix("/"), !path.contains("\n"), URL(fileURLWithPath: path).lastPathComponent == "Caskroom" else { throw HomebrewError.invalidMetadata }
            let info = try await CommandRunner().run(executable: executable, arguments: ["info", "--json=v2", "--installed", "--cask"], environment: env)
            guard info.exitStatus == 0 else { throw HomebrewError.commandFailed(info.exitStatus) }
            return (executable, URL(fileURLWithPath: path), try ManagedCask.decode(info.stdout))
        }
        loading = work
        defer { loading = nil }
        let result = try await work.value
        cached = (Date(), result.0, result.1, result.2)
        return result
    }
    func invalidateInventory() { cached = nil }

    func plan(for app: App.Bundle) async throws -> HomebrewPlan? {
        let (executable, room, casks) = try await snapshot()
        let matches = casks.filter { $0.owns(app, caskroom: room) }
        guard matches.count == 1, let cask = matches.first, FileManager.default.isWritableFile(atPath: app.fileURL.deletingLastPathComponent().path),
              let team = try? signatureCheck(app.fileURL) else { return nil }
        return HomebrewPlan(executable: executable, caskroom: room, cask: cask, app: app, teamIdentifier: team)
    }
    func install(_ plan: HomebrewPlan, output: @escaping @Sendable (Data, Bool) -> Void) async throws {
        guard !installing else { throw HomebrewError.busy }
        installing = true
        defer { installing = false; cached = nil }
        let (executable, room, casks) = try await snapshot(force: true)
        try Task.checkCancellation()
        guard executable == plan.executable, room == plan.caskroom,
              let fresh = BundleCollector.bundle(forAppAt: plan.app.fileURL), fresh.bundleIdentifier == plan.app.bundleIdentifier,
              casks.filter({ $0.owns(fresh, caskroom: room) }) == [plan.cask], plan.cask.outdated,
              try signatureCheck(fresh.fileURL) == plan.teamIdentifier else { throw HomebrewError.ownershipChanged }
        Logger(subsystem: "fr.squamifer.Update", category: "homebrew").notice("upgrade.start token=\(plan.cask.token, privacy: .public)")
        let result = try await CommandRunner().run(executable: executable, arguments: Self.upgradeArguments(token: plan.cask.token), environment: Self.environment(for: executable), timeout: 1800, output: output)
        Logger(subsystem: "fr.squamifer.Update", category: "homebrew").notice("upgrade.exit status=\(result.exitStatus)")
        guard result.exitStatus == 0 else { throw HomebrewError.commandFailed(result.exitStatus) }
    }
    nonisolated static func upgradeArguments(token: String) -> [String] { ["upgrade", "--cask", "--verbose", token] }
}

final class HomebrewUpdateOperation: UpdateOperation, @unchecked Sendable {
    private let plan: HomebrewPlan
    private var task: Task<Void, Never>?
    private let taskLock = NSLock()
    init(plan: HomebrewPlan) {
        self.plan = plan
        super.init(bundleIdentifier: plan.app.bundleIdentifier, appIdentifier: plan.app.identifier)
        provider = .homebrew; originalVersion = plan.app.version
        expectedVersion = VersionParser.parse(combinedVersionNumber: plan.cask.version)
        expectedTeamIdentifier = plan.teamIdentifier
    }
    override func execute() {
        super.execute()
        // The operation stays alive through install/validation; output callbacks remain weak.
        let work = Task { [self] in
            do {
                try Task.checkCancellation()
                try await HomebrewProvider.shared.install(plan) { [weak self] data, _ in
                    let text = String(decoding: data, as: UTF8.self)
                    // Only real phase markers are exposed; no fabricated percentage.
                    if text.contains("Downloading") { self?.progressState = .downloading(loadedSize: 0, totalSize: 0) }
                    if text.contains("Installing Cask") || text.contains("Moving App") { self?.progressState = .installing }
                }
                finish()
            } catch is CancellationError { finish() }
              catch { finish(with: error) }
        }
        taskLock.withLock { task = work }
        if isCancelled { work.cancel() }
    }
    override func cancel() { super.cancel(); taskLock.withLock { task }?.cancel() }
}
