// Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
import AppKit

enum UpdateCapability: String, Codable, CaseIterable {
    case installable, downloadable, checkOnly, externalUpdater, unsupported
    var canInstall: Bool { self == .installable }
    var label: String { NSLocalizedString("Capability_" + rawValue, comment: "Update capability") }
    var statusImage: NSImage? {
        let symbol: String
        switch self {
        case .installable: symbol = "arrow.down.circle.fill"
        case .externalUpdater: symbol = "arrow.up.forward.app"
        case .checkOnly: symbol = "info.circle"
        case .downloadable: symbol = "arrow.down.doc"
        case .unsupported: symbol = "questionmark.circle"
        }
        return NSImage(systemSymbolName: symbol, accessibilityDescription: label)
    }
    var explanation: String { NSLocalizedString("CapabilityExplanation_" + rawValue, comment: "Real update capability") }
}

extension App {
    var capability: UpdateCapability {
        if isCachedResult { return .checkOnly }
        guard source != .none else { return .unsupported }
        if usesBuiltInUpdater { return .installable }
        if externalUpdaterName != nil || source == .appStore { return .externalUpdater }
        return .checkOnly
    }
}
