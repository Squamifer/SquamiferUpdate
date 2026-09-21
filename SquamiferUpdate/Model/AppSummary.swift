// Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
import Foundation

struct AppSummary {
    let total: Int
    let current: Int
    let updates: Int
    let installable: Int
    let external: Int
    let checkOnly: Int
    let errors: Int
    let unknown: Int
    let ignored: Int
    init(_ apps: [App], operationFailures: Set<URL> = []) {
        total = apps.count
        current = apps.filter { $0.hasUpdateInformation && !$0.isCachedResult && !$0.updateAvailable }.count
        let available = apps.filter { $0.updateAvailable && !$0.isIgnored && !$0.isSnoozed }
        updates = available.count
        installable = available.filter { $0.capability == .installable }.count
        external = available.filter { $0.capability == .externalUpdater }.count
        checkOnly = available.filter { $0.capability == .checkOnly }.count
        errors = apps.filter { $0.hasCheckError || operationFailures.contains($0.identifier) }.count
        unknown = apps.filter { !$0.hasUpdateInformation && !$0.hasCheckError }.count
        ignored = apps.filter { $0.isIgnored }.count
    }
}

extension App {
    var hasCheckError: Bool {
        guard let error else { return false }
        if source == .none, case UpdateError.updateInfoUnavailable = error { return false }
        return true
    }
}
