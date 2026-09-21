// Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
import Foundation

enum CheckFrequency: Int, CaseIterable {
    case manual, daily, weekly
    var interval: TimeInterval? {
        switch self { case .manual: nil; case .daily: 86_400; case .weekly: 7 * 86_400 }
    }
    var title: String { NSLocalizedString(["ChecksManual", "ChecksDaily", "ChecksWeekly"][rawValue], comment: "Check frequency") }
    func isDue(last: Date?, now: Date = Date()) -> Bool {
        guard let interval else { return false }
        guard let last, last <= now else { return true }
        return now.timeIntervalSince(last) >= interval
    }
}

/// A version identity, rather than a changing count, prevents duplicate notifications after relaunch.
struct UpdateNotificationLedger {
    private(set) var seen: [String: String]
    init(seen: [String: String] = [:]) { self.seen = seen }
    mutating func newUpdates(in apps: [App]) -> [App] {
        var result: [App] = []
        for app in apps where !app.isCachedResult && app.hasUpdateInformation {
            let key = app.bundleIdentifier + "|" + app.identifier.path
            if app.isSnoozed { seen.removeValue(forKey: key); continue }
            guard app.updateAvailable, !app.isIgnored, let version = app.remoteVersion else { continue }
            let value = (try? JSONEncoder().encode([version.versionNumber, version.buildNumber]).base64EncodedString()) ?? ""
            if seen[key] != value { result.append(app); seen[key] = value }
        }
        // Directory discovery can publish empty/partial inventories. Do not forget versions
        // there, or a relaunch would notify the same updates again.
        if seen.count > 2_000 {
            let identities = Set(apps.map { $0.bundleIdentifier + "|" + $0.identifier.path })
            let ordered = seen.sorted {
                let left = identities.contains($0.key), right = identities.contains($1.key)
                return left == right ? $0.key < $1.key : left
            }
            seen = Dictionary(uniqueKeysWithValues: ordered.prefix(2_000).map { ($0.key, $0.value) })
        }
        return result
    }
}
