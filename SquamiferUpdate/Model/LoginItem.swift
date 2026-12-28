// Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
import AppKit
import ServiceManagement

/// Opening the application at login. macOS owns this setting, which can also be changed in System Settings,
/// so its state is read from there each time and never stored by the application.
@MainActor struct LoginItem {
    enum Outcome: Equatable { case applied, needsApproval, failed(String) }

    /// Whether this event is macOS opening the application at login. Only readable while the application finishes launching.
    static func opened(by event: NSAppleEventDescriptor?) -> Bool {
        event?.eventID == AEEventID(kAEOpenApplication)
            && event?.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue == OSType(keyAELaunchedAsLogInItem)
    }

    var status: () -> SMAppService.Status
    var register: () throws -> Void
    var unregister: () throws -> Void

    static let system = LoginItem(status: { SMAppService.mainApp.status }, register: { try SMAppService.mainApp.register() }, unregister: { try SMAppService.mainApp.unregister() })

    /// An item waiting for approval does not open anything yet.
    var isEnabled: Bool { status() == .enabled }

    func setEnabled(_ enabled: Bool) -> Outcome {
        guard enabled != isEnabled else { return .applied }
        var failure: String?
        do { try enabled ? register() : unregister() } catch { failure = error.localizedDescription }
        // The resulting state decides: registering an item turned off in System Settings throws, but only needs approval.
        if isEnabled == enabled { return .applied }
        if enabled, status() == .requiresApproval { return .needsApproval }
        return .failed(failure ?? NSLocalizedString("ChecksLoginFailed", comment: "Login item could not be changed"))
    }
}
