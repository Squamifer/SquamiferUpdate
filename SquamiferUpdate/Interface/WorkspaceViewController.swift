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

/// Immutable, local snapshot shared by preview, clipboard and file export.
struct DiagnosticReport {
    let summary: String
    let details: String

    func text(includingDetails: Bool) -> String {
        summary + (includingDetails ? details : "\nApplication inventory and operation details omitted.\n")
    }

    static func capture(apps: [App], history: [HistoryEntry], historyError: String?, now: Date = Date(), defaults: UserDefaults = .standard) -> DiagnosticReport {
        let info = Bundle.main.infoDictionary ?? [:]
        let date = ISO8601DateFormatter()
        func stamp(_ value: Date?) -> String { value.map { date.string(from: $0) } ?? "never" }
        func state(_ app: App) -> String {
            if app.isCachedResult { return "cached-unverified" }
            if app.hasCheckError { return "check-failed" }
            guard app.hasUpdateInformation else { return "unverified" }
            return app.updateAvailable ? "update-available" : "current"
        }
        let counts = Dictionary(grouping: apps, by: state).mapValues(\.count)
        let frequency = CheckFrequency(rawValue: defaults.integer(forKey: "CheckFrequency")) ?? .manual
        var summary = ["Squamifer Update diagnostic", "Generated: \(date.string(from: now))",
            "App: \(info["CFBundleShortVersionString"] ?? "unknown") (\(info["CFBundleVersion"] ?? "unknown"))",
            ProcessInfo.processInfo.operatingSystemVersionString,
            "Self-update: \(SelfUpdateConfiguration.canEnable(info) ? "signed GitHub feed" : "manual GitHub release check")",
            "Homebrew: \(HomebrewProvider.discover() == nil ? "unavailable" : "available")",
            "", "Checks: frequency=\(frequency); lastFullCheck=\(stamp(defaults.object(forKey: "LastFullCheck") as? Date))",
            "Preferences: notifications=\(defaults.bool(forKey: "UpdateNotifications")); menuBar=\(defaults.bool(forKey: "MenuBarMode"))",
            "Notification delivery permission: not included", "", "Inventory summary (\(apps.count))"]
        for key in ["current", "update-available", "check-failed", "unverified", "cached-unverified"] { summary.append("\(key): \(counts[key, default: 0])") }
        summary.append("Flags: ignored=\(apps.filter(\.isIgnored).count); snoozed=\(apps.filter { $0.snoozedUntil.map { $0 > now } ?? false }.count)")
        summary.append("History: \(history.count) operations; storage=\(historyError == nil ? "readable" : "error")")

        var details = ["", "Application inventory (\(apps.count))"]
        for app in apps.sorted(by: { ($0.name, $0.bundleIdentifier) < ($1.name, $1.bundleIdentifier) }) {
            let snoozed = app.snoozedUntil.map { $0 > now } ?? false
            details.append("\(app.name) | \(app.bundleIdentifier) | \(HistoryEntry.version(app.version)) → \(HistoryEntry.version(app.remoteVersion)) | source=\(app.source.rawValue) | capability=\(app.capability.rawValue)")
            details.append("  result=\(state(app)); checkedAt=\(stamp(app.checkedAt)); cached=\(app.isCachedResult); ignored=\(app.isIgnored); snoozed=\(snoozed); snoozedUntil=\(app.snoozedUntil.map { date.string(from: $0) } ?? "none")")
            if let error = app.error { details.append("  Error: " + DiagnosticRedaction.clean(error.localizedDescription)) }
        }
        details += ["", "Recent local operations (\(min(history.count, 50)) of \(history.count))"]
        for item in history.prefix(50) {
            details.append("\(date.string(from: item.date)) | \(item.appName) | \(item.oldVersion) → \(item.targetVersion) | \(item.provider) | \(item.outcome.rawValue)")
            if let error = item.error { details.append("  Error: " + DiagnosticRedaction.clean(error)) }
        }
        if let historyError { details.append("History storage: " + DiagnosticRedaction.clean(historyError)) }
        // Clean each line, not the whole report: the redactor's per-field size bound must not truncate the inventory.
        func render(_ lines: [String]) -> String { lines.map { DiagnosticRedaction.clean($0) }.joined(separator: "\n") + "\n" }
        return DiagnosticReport(summary: render(summary), details: render(details))
    }

    static func write(_ text: String, to destination: URL) throws {
        try text.write(to: destination, atomically: true, encoding: .utf8)
    }
}

@MainActor enum DiagnosticExporter {
    static func present(apps: [App], in parent: NSWindow) {
        guard parent.attachedSheet == nil else { return }
        OperationHistory.shared.snapshot { [weak parent] history, error in
            guard let parent, parent.attachedSheet == nil else { return }
            let report = DiagnosticReport.capture(apps: apps, history: history, historyError: error)
            let controller = DiagnosticPreviewController(report: report)
            let sheet = NSWindow(contentViewController: controller)
            sheet.title = NSLocalizedString("DiagnosticTitle", comment: "Local diagnostic preview")
            sheet.styleMask = [.titled, .resizable]
            sheet.setContentSize(NSSize(width: 660, height: 540))
            sheet.contentMinSize = NSSize(width: 560, height: 460)
            parent.beginSheet(sheet) { _ in sheet.orderOut(nil) }
        }
    }
}

/// The sheet owns a single snapshot; merely opening it never saves or copies anything.
@MainActor final class DiagnosticPreviewController: NSViewController {
    private let report: DiagnosticReport
    private let pasteboard: NSPasteboard
    private let text = NSTextView()
    private let includeDetails = NSButton(checkboxWithTitle: NSLocalizedString("DiagnosticIncludeDetails", comment: "Opt into inventory and history"), target: nil, action: nil)
    private let status = NSTextField(labelWithString: "")
    private let save = NSButton(title: NSLocalizedString("DiagnosticSave", comment: "Save report"), target: nil, action: nil)

    init(report: DiagnosticReport, pasteboard: NSPasteboard = .general) {
        self.report = report; self.pasteboard = pasteboard
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { nil }

    override func loadView() {
        view = NSView(frame: NSRect(x: 0, y: 0, width: 660, height: 540))
        let title = NSTextField(labelWithString: NSLocalizedString("DiagnosticTitle", comment: "Diagnostic preview"))
        title.font = .systemFont(ofSize: 20, weight: .semibold)
        let description = NSTextField(wrappingLabelWithString: NSLocalizedString("DiagnosticDescription", comment: "Local report and optional details"))
        description.textColor = .secondaryLabelColor; description.font = .systemFont(ofSize: 12)
        includeDetails.state = .off; includeDetails.target = self; includeDetails.action = #selector(changeDetails(_:))
        includeDetails.identifier = .init("diagnostic.includeDetails")

        let scroll = NSScrollView(); scroll.hasVerticalScroller = true; scroll.borderType = .bezelBorder
        text.isEditable = false; text.isSelectable = true; text.isRichText = false
        text.isAutomaticLinkDetectionEnabled = false
        text.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        text.textContainerInset = NSSize(width: 10, height: 10)
        text.isVerticallyResizable = true; text.isHorizontallyResizable = false
        text.autoresizingMask = [.width]
        text.textContainer?.widthTracksTextView = true
        text.textContainer?.containerSize = NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude)
        text.identifier = .init("diagnostic.text")
        text.setAccessibilityLabel(NSLocalizedString("DiagnosticContent", comment: "Report content"))
        scroll.documentView = text
        scroll.heightAnchor.constraint(greaterThanOrEqualToConstant: 220).isActive = true

        let close = NSButton(title: NSLocalizedString("DiagnosticClose", comment: "Close preview"), target: self, action: #selector(closePreview(_:)))
        let copy = NSButton(title: NSLocalizedString("DiagnosticCopy", comment: "Copy displayed report"), target: self, action: #selector(copyReport(_:)))
        copy.identifier = .init("diagnostic.copy")
        save.target = self; save.action = #selector(saveReport(_:)); save.identifier = .init("diagnostic.save")
        close.identifier = .init("diagnostic.close")
        for button in [close, copy, save] { button.bezelStyle = .rounded }
        status.font = .systemFont(ofSize: 11); status.textColor = .secondaryLabelColor
        status.identifier = .init("diagnostic.status")
        status.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let actions = NSStackView(views: [status, close, copy, save]); actions.orientation = .horizontal; actions.spacing = 10
        for button in [close, copy, save] { button.setContentCompressionResistancePriority(.required, for: .horizontal) }

        let stack = NSStackView(views: [title, description, includeDetails, scroll, actions])
        stack.orientation = .vertical; stack.alignment = .leading; stack.spacing = 14
        stack.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(stack)
        NSLayoutConstraint.activate([stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20), stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            stack.topAnchor.constraint(equalTo: view.topAnchor, constant: 20), stack.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -20)])
        for child in [description, scroll, actions] { child.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true }
        updateText()
    }

    private func updateText() {
        text.string = report.text(includingDetails: includeDetails.state == .on)
        text.scrollRangeToVisible(NSRange(location: 0, length: 0)); status.stringValue = ""
    }
    @objc private func changeDetails(_ sender: Any?) { updateText() }
    @objc private func copyReport(_ sender: Any?) {
        pasteboard.clearContents()
        let copied = pasteboard.setString(text.string, forType: .string)
        status.stringValue = NSLocalizedString(copied ? "DiagnosticCopied" : "DiagnosticCopyFailed", comment: "Clipboard result")
    }
    @objc private func closePreview(_ sender: Any?) {
        guard let window = view.window else { return }
        if let parent = window.sheetParent { parent.endSheet(window) }
        else { window.close() }
    }
    @objc private func saveReport(_ sender: Any?) {
        guard let window = view.window else { return }
        let contents = text.string
        let panel = NSSavePanel(); panel.allowedContentTypes = [.plainText]
        panel.nameFieldStringValue = "Squamifer-Update-diagnostic.txt"
        save.isEnabled = false
        panel.beginSheetModal(for: window) { [weak self, weak window] response in
            guard response == .OK, let destination = panel.url else { self?.save.isEnabled = true; return }
            DispatchQueue.global(qos: .utility).async {
                let result = Result { try DiagnosticReport.write(contents, to: destination) }
                DispatchQueue.main.async { [weak self, weak window] in
                    self?.save.isEnabled = true
                    switch result {
                    case .success: self?.status.stringValue = NSLocalizedString("DiagnosticSaved", comment: "Report saved")
                    case .failure(let error):
                        guard let window, window.isVisible else { return }
                        NSAlert(error: error).beginSheetModal(for: window)
                    }
                }
            }
        }
    }
}
