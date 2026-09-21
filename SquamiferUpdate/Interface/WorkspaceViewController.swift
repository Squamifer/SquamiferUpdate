// Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
import AppKit
import UniformTypeIdentifiers

enum WorkspaceRoute: Int, CaseIterable {
    case updates, allApps, history, ignored, settings
    var title: String { NSLocalizedString("Nav_\(self)", comment: "Workspace navigation") }
    var symbol: String {
        switch self {
        case .updates: "arrow.down.circle"
        case .allApps: "square.grid.2x2"
        case .history: "clock.arrow.circlepath"
        case .ignored: "eye.slash"
        case .settings: "gearshape"
        }
    }
}

/// Standard save panel shared by the main window's More menu.
@MainActor enum DiagnosticExporter {
    static func present(apps: [App], in window: NSWindow) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.plainText]
        panel.nameFieldStringValue = "Squamifer-Update-diagnostic.txt"
        panel.beginSheetModal(for: window) { response in
            guard response == .OK, let destination = panel.url else { return }
            OperationHistory.shared.snapshot { history, error in
                let report = DiagnosticReport.make(apps: apps, history: history, historyError: error)
                DispatchQueue.global(qos: .utility).async {
                    do { try report.write(to: destination, atomically: true, encoding: .utf8) }
                    catch { DispatchQueue.main.async { NSAlert(error: error).beginSheetModal(for: window) } }
                }
            }
        }
    }
}

enum DiagnosticReport {
    static func make(apps: [App], history: [HistoryEntry], historyError: String?) -> String {
        let info = Bundle.main.infoDictionary ?? [:]
        var lines = ["Squamifer Update diagnostic", "Generated: \(ISO8601DateFormatter().string(from: Date()))", "App: \(info["CFBundleShortVersionString"] ?? "unknown") (\(info["CFBundleVersion"] ?? "unknown"))", ProcessInfo.processInfo.operatingSystemVersionString,
                     "Self-update: \(SelfUpdateConfiguration.canEnable(Bundle.main.infoDictionary ?? [:]) ? "signed GitHub feed" : "manual GitHub release check"); privileged App Store install: disabled", "Homebrew: \(HomebrewProvider.discover()?.path ?? "unavailable")", "", "Applications (\(apps.count))"]
        for app in apps.sorted(by: { $0.name < $1.name }) {
            lines.append("\(app.name) | \(app.bundleIdentifier) | \(HistoryEntry.version(app.version)) → \(HistoryEntry.version(app.remoteVersion)) | \(app.source.rawValue) | \(app.capability.rawValue) | ignored=\(app.isIgnored)")
            if let error = app.error { lines.append("  \(DiagnosticRedaction.clean(error.localizedDescription))") }
        }
        lines += ["", "Recent local operations"]
        for item in history.prefix(50) { lines.append("\(ISO8601DateFormatter().string(from: item.date)) | \(item.appName) | \(item.oldVersion) → \(item.targetVersion) | \(item.provider) | \(item.outcome.rawValue) | \(item.error ?? "")") }
        if let historyError { lines.append(historyError) }
        return lines.map { DiagnosticRedaction.clean($0) }.joined(separator: "\n") + "\n"
    }
}
