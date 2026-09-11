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

final class WorkspaceViewController: NSViewController {
    private let appsController: NSViewController
    private let historyController = HistoryViewController()
    private let onNavigate: (WorkspaceRoute) -> Void
    private var navigationButtons: [WorkspaceRoute: NSButton] = [:]
    private var counters: [NSTextField] = []
    private let status = NSTextField(labelWithString: "")
    private var apps: [App] = []
    private var currentRoute = WorkspaceRoute.updates
    init(appsController: NSViewController, onNavigate: @escaping (WorkspaceRoute) -> Void) {
        self.appsController = appsController; self.onNavigate = onNavigate
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { nil }
    override func loadView() {
        view = NSView(frame: NSRect(x: 0, y: 0, width: 1140, height: 700))
        let sidebar = NSVisualEffectView(); sidebar.material = .sidebar; sidebar.blendingMode = .behindWindow
        let main = NSView()
        for child in [sidebar, main] { child.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(child) }
        NSLayoutConstraint.activate([
            sidebar.leadingAnchor.constraint(equalTo: view.leadingAnchor), sidebar.topAnchor.constraint(equalTo: view.topAnchor), sidebar.bottomAnchor.constraint(equalTo: view.bottomAnchor), sidebar.widthAnchor.constraint(equalToConstant: 170),
            main.leadingAnchor.constraint(equalTo: sidebar.trailingAnchor), main.trailingAnchor.constraint(equalTo: view.trailingAnchor), main.topAnchor.constraint(equalTo: view.topAnchor), main.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        let brand = NSTextField(labelWithString: "SQUAMIFER")
        brand.font = .systemFont(ofSize: 11, weight: .semibold); brand.textColor = .secondaryLabelColor
        let navigation = NSStackView(); navigation.orientation = .vertical; navigation.alignment = .leading; navigation.spacing = 8
        navigation.addArrangedSubview(brand)
        navigation.setCustomSpacing(20, after: brand)
        for route in WorkspaceRoute.allCases {
            let button = NSButton(title: route.title, target: self, action: #selector(navigate(_:)))
            button.tag = route.rawValue; button.image = NSImage(systemSymbolName: route.symbol, accessibilityDescription: nil)
            button.imagePosition = .imageLeading; button.alignment = .left; button.bezelStyle = .recessed; button.setButtonType(.pushOnPushOff)
            button.font = .systemFont(ofSize: 13, weight: .medium)
            button.setAccessibilityLabel(route.title); button.identifier = NSUserInterfaceItemIdentifier("nav.\(route)")
            button.widthAnchor.constraint(equalToConstant: 146).isActive = true
            button.heightAnchor.constraint(equalToConstant: 34).isActive = true
            navigation.addArrangedSubview(button); navigationButtons[route] = button
        }
        let diagnostic = NSButton(title: NSLocalizedString("DiagnosticAction", comment: "Export diagnostics"), target: self, action: #selector(exportDiagnostics(_:)))
        diagnostic.bezelStyle = .accessoryBarAction; diagnostic.font = .systemFont(ofSize: 11)
        diagnostic.image = NSImage(systemSymbolName: "square.and.arrow.up", accessibilityDescription: nil); diagnostic.imagePosition = .imageLeading
        navigation.translatesAutoresizingMaskIntoConstraints = false; diagnostic.translatesAutoresizingMaskIntoConstraints = false
        sidebar.addSubview(navigation); sidebar.addSubview(diagnostic)
        NSLayoutConstraint.activate([navigation.topAnchor.constraint(equalTo: sidebar.topAnchor, constant: 24), navigation.leadingAnchor.constraint(equalTo: sidebar.leadingAnchor, constant: 12),
            diagnostic.leadingAnchor.constraint(equalTo: sidebar.leadingAnchor, constant: 12), diagnostic.bottomAnchor.constraint(equalTo: sidebar.bottomAnchor, constant: -18)])

        let metrics = NSStackView(); metrics.orientation = .horizontal; metrics.distribution = .fillEqually; metrics.spacing = 12
        for key in ["Current", "Updates", "Installable", "External", "Unknown", "Errors"] {
            let number = NSTextField(labelWithString: "—"); number.font = .monospacedDigitSystemFont(ofSize: 26, weight: .medium)
            number.textColor = key == "Errors" ? .systemOrange : (key == "Installable" ? .controlAccentColor : .labelColor)
            let label = NSTextField(labelWithString: NSLocalizedString("Summary_" + key, comment: "Inventory metric")); label.font = .systemFont(ofSize: 11); label.textColor = .secondaryLabelColor
            let column = NSStackView(views: [number, label]); column.orientation = .vertical; column.alignment = .leading; column.spacing = 4
            metrics.addArrangedSubview(column); counters.append(number)
        }
        status.font = .systemFont(ofSize: 11); status.textColor = .secondaryLabelColor; status.lineBreakMode = .byTruncatingTail
        let body = NSView()
        for child in [metrics, status, body] { child.translatesAutoresizingMaskIntoConstraints = false; main.addSubview(child) }
        NSLayoutConstraint.activate([metrics.heightAnchor.constraint(equalToConstant: 60), metrics.topAnchor.constraint(equalTo: main.topAnchor, constant: 18), metrics.leadingAnchor.constraint(equalTo: main.leadingAnchor, constant: 24), metrics.trailingAnchor.constraint(equalTo: main.trailingAnchor, constant: -24),
            status.topAnchor.constraint(equalTo: metrics.bottomAnchor, constant: 12), status.leadingAnchor.constraint(equalTo: metrics.leadingAnchor), status.trailingAnchor.constraint(equalTo: metrics.trailingAnchor),
            body.topAnchor.constraint(equalTo: status.bottomAnchor, constant: 14), body.leadingAnchor.constraint(equalTo: main.leadingAnchor), body.trailingAnchor.constraint(equalTo: main.trailingAnchor), body.bottomAnchor.constraint(equalTo: main.bottomAnchor)])
        for controller in [appsController, historyController] {
            addChild(controller); controller.view.translatesAutoresizingMaskIntoConstraints = false; body.addSubview(controller.view)
            NSLayoutConstraint.activate([controller.view.topAnchor.constraint(equalTo: body.topAnchor), controller.view.bottomAnchor.constraint(equalTo: body.bottomAnchor), controller.view.leadingAnchor.constraint(equalTo: body.leadingAnchor), controller.view.trailingAnchor.constraint(equalTo: body.trailingAnchor)])
        }
        select(.updates)
    }
    @objc private func navigate(_ sender: NSButton) {
        guard let route = WorkspaceRoute(rawValue: sender.tag) else { return }
        onNavigate(route)
        if route == .settings { select(currentRoute) } else { select(route) }
    }
    func select(_ route: WorkspaceRoute) {
        currentRoute = route
        for (key, button) in navigationButtons { button.state = key == route ? .on : .off }
        appsController.view.isHidden = route == .history
        historyController.view.isHidden = route != .history
        if route == .history { historyController.refresh() }
    }
    func update(apps: [App], scanning: Bool) {
        self.apps = apps
        let summary = AppSummary(apps, operationFailures: UpdateQueue.shared.failedIdentifiers)
        for (field, value) in zip(counters, [summary.current, summary.updates, summary.installable, summary.external, summary.unknown, summary.errors]) { field.integerValue = value }
        status.stringValue = String(format: NSLocalizedString(scanning ? "InventoryScanning" : "InventoryReady", comment: "Inventory summary"), summary.total, summary.checkOnly, summary.ignored)
        status.setAccessibilityLabel(status.stringValue)
    }
    @objc func exportDiagnostics(_ sender: Any?) {
        guard let window = view.window else { return }
        let panel = NSSavePanel(); panel.allowedContentTypes = [.plainText]; panel.nameFieldStringValue = "Squamifer-Update-diagnostic.txt"
        panel.beginSheetModal(for: window) { response in
            guard response == .OK, let destination = panel.url else { return }
            let apps = self.apps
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
                     "Self-update: disabled; privileged App Store install: disabled", "Homebrew: \(HomebrewProvider.discover()?.path ?? "unavailable")", "", "Applications (\(apps.count))"]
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
