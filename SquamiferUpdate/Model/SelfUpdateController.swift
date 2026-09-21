// Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
import Foundation
import Sparkle

enum SelfUpdateConfiguration {
    static let feed = "https://github.com/Squamifer/SquamiferUpdate/releases/latest/download/appcast.xml"
    static let publicKey = "5z9KoB9ObncJIo7Ne/zsASi9wF+RZhprpe8c1r6bk6I="
    /// Release-only, pinned to this fork and its dedicated signing identity.
    static func canEnable(_ info: [String: Any]) -> Bool {
        guard info["CFBundleIdentifier"] as? String == "fr.squamifer.Update",
              (info["SquamiferSelfUpdateEnabled"] as? Bool == true || info["SquamiferSelfUpdateEnabled"] as? String == "YES"),
              let feed = info["SUFeedURL"] as? String, let url = URL(string: feed), NetworkPolicy.isHTTPS(url),
              feed == Self.feed,
              let key = info["SUPublicEDKey"] as? String, key == Self.publicKey,
              info["SURequireSignedFeed"] as? Bool == true, info["SUVerifyUpdateBeforeExtraction"] as? Bool == true,
              (info["SUSignedFeedFailureExpirationInterval"] as? NSNumber)?.doubleValue == 0,
              info["SUPublicDSAKey"] == nil, info["SUPublicDSAKeyFile"] == nil else { return false }
        return true
    }
}

/// Does not construct a Sparkle updater at all for unconfigured/development builds.
final class SelfUpdateController: NSObject, SPUUpdaterDelegate {
    private var controller: SPUStandardUpdaterController?
    var isEnabled: Bool { controller != nil }
    override init() {
        super.init()
        if SelfUpdateConfiguration.canEnable(Bundle.main.infoDictionary ?? [:]) {
            controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: self, userDriverDelegate: nil)
        } else { controller = nil }
    }
    func feedURLString(for updater: SPUUpdater) -> String? { SelfUpdateConfiguration.feed }
    func checkForUpdates(_ sender: Any?) { controller?.checkForUpdates(sender) }
}
