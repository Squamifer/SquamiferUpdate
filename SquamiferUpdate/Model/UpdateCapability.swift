// Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
import Foundation

enum UpdateCapability: String, Codable, CaseIterable {
    case installable, downloadable, checkOnly, externalUpdater, unsupported
    var canInstall: Bool { self == .installable }
    var label: String { NSLocalizedString("Capability_" + rawValue, comment: "Update capability") }
}

extension App {
    var capability: UpdateCapability {
        guard source != .none else { return .unsupported }
        if usesBuiltInUpdater { return .installable }
        if externalUpdaterName != nil || source == .appStore { return .externalUpdater }
        return .checkOnly
    }
}
