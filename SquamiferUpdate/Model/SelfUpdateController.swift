// Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
import Foundation
import Sparkle

enum SelfUpdateConfiguration {
    /// All gates must be deliberately supplied by a future reviewed release configuration.
    static func canEnable(_ info: [String: Any]) -> Bool {
        guard info["CFBundleIdentifier"] as? String == "fr.squamifer.Update",
              info["SquamiferSelfUpdateEnabled"] as? Bool == true,
              let feed = info["SUFeedURL"] as? String, let url = URL(string: feed), NetworkPolicy.isHTTPS(url),
              let host = url.host?.lowercased(), ["squamifer.fr", "updates.squamifer.fr"].contains(host),
              let key = info["SUPublicEDKey"] as? String, Data(base64Encoded: key)?.count == 32,
              info["SUPublicDSAKey"] == nil, info["SUPublicDSAKeyFile"] == nil else { return false }
        return true
    }
}

/// Does not construct a Sparkle updater at all for unconfigured/development builds.
final class SelfUpdateController {
    private let controller: SPUStandardUpdaterController?
    var isEnabled: Bool { controller != nil }
    init() {
        if SelfUpdateConfiguration.canEnable(Bundle.main.infoDictionary ?? [:]) {
            controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)
        } else { controller = nil }
    }
    func checkForUpdates(_ sender: Any?) { controller?.checkForUpdates(sender) }
}
