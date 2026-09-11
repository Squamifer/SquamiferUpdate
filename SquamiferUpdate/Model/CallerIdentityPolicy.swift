// Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
import Foundation

/// Shared by the signed helper and security tests. No caller-selected identifiers or requirement fragments.
enum CallerIdentityPolicy {
    static func requirement(team: String) -> String? {
        guard team.range(of: "^[A-Z0-9]{10}$", options: .regularExpression) != nil else { return nil }
        return "anchor apple generic and identifier \"fr.squamifer.Update\" and certificate leaf[subject.OU] = \"\(team)\""
    }
}
