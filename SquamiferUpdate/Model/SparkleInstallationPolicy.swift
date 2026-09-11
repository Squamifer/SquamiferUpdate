// Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
import Foundation

enum SparkleInstallationPolicy {
    static func canInstall(url: URL?, publicKey: String?, publisherTeam: String?, isMajorUpgrade: Bool) -> Bool {
        guard let url, NetworkPolicy.isHTTPS(url), !isMajorUpgrade,
              let publicKey, Data(base64Encoded: publicKey)?.count == 32,
              let publisherTeam, CallerIdentityPolicy.requirement(team: publisherTeam) != nil else { return false }
        return true
    }
    static func matches(expected: Version?, displayVersion: String, buildVersion: String) -> Bool {
        guard let expected, !expected.isEmpty else { return false }
        return (expected.versionNumber.map { $0 == displayVersion } ?? true)
            && (expected.buildNumber.map { $0 == buildVersion } ?? true)
    }
}
