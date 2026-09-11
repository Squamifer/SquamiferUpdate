// Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
import AppKit

final class HistoryViewController: NSViewController, NSTableViewDataSource, NSTableViewDelegate {
    private let table = NSTableView()
    private let details = NSTextField(wrappingLabelWithString: "")
    private let empty = NSTextField(wrappingLabelWithString: NSLocalizedString("HistoryEmpty", comment: "No update history"))
    private var records: [HistoryEntry] = []
    private var observer: NSObjectProtocol?
    override func loadView() {
        view = NSView()
        let title = NSTextField(labelWithString: WorkspaceRoute.history.title); title.font = .systemFont(ofSize: 22, weight: .semibold)
        let subtitle = NSTextField(wrappingLabelWithString: NSLocalizedString("HistoryDescription", comment: "Local history semantics")); subtitle.textColor = .secondaryLabelColor
        let scroll = NSScrollView(); scroll.hasVerticalScroller = true; scroll.borderType = .noBorder
        table.delegate = self; table.dataSource = self; table.rowHeight = 42; table.usesAlternatingRowBackgroundColors = true; table.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle
        table.setAccessibilityLabel(WorkspaceRoute.history.title)
        for (key, width) in [("Date", 145.0), ("App", 150.0), ("Versions", 170.0), ("Provider", 95.0), ("Result", 180.0)] {
            let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(key)); column.title = NSLocalizedString("HistoryColumn_" + key, comment: "History column"); column.width = width; column.minWidth = 70; table.addTableColumn(column)
        }
        scroll.documentView = table; details.textColor = .secondaryLabelColor; details.isSelectable = true
        empty.textColor = .secondaryLabelColor; empty.alignment = .center
        for child in [title, subtitle, scroll, details, empty] { child.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(child) }
        NSLayoutConstraint.activate([title.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24), title.topAnchor.constraint(equalTo: view.topAnchor, constant: 16),
            subtitle.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 8), subtitle.leadingAnchor.constraint(equalTo: title.leadingAnchor), subtitle.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24),
            scroll.topAnchor.constraint(equalTo: subtitle.bottomAnchor, constant: 20), scroll.leadingAnchor.constraint(equalTo: title.leadingAnchor), scroll.trailingAnchor.constraint(equalTo: subtitle.trailingAnchor), scroll.bottomAnchor.constraint(equalTo: details.topAnchor, constant: -12),
            details.leadingAnchor.constraint(equalTo: title.leadingAnchor), details.trailingAnchor.constraint(equalTo: subtitle.trailingAnchor), details.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -20), details.heightAnchor.constraint(equalToConstant: 64),
            empty.centerXAnchor.constraint(equalTo: scroll.centerXAnchor), empty.centerYAnchor.constraint(equalTo: scroll.centerYAnchor), empty.widthAnchor.constraint(lessThanOrEqualToConstant: 500)])
        observer = NotificationCenter.default.addObserver(forName: OperationHistory.didChange, object: OperationHistory.shared, queue: .main) { [weak self] _ in self?.refresh() }
        refresh()
    }
    deinit { if let observer { NotificationCenter.default.removeObserver(observer) } }
    func refresh() {
        guard isViewLoaded else { return }
        OperationHistory.shared.snapshot { [weak self] records, error in
            guard let self else { return }
            self.records = records; self.table.usesAlternatingRowBackgroundColors = !records.isEmpty
            self.table.reloadData(); self.empty.isHidden = !records.isEmpty
            self.details.stringValue = error ?? ""
        }
    }
    func numberOfRows(in tableView: NSTableView) -> Int { records.count }
    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard records.indices.contains(row), let key = tableColumn?.identifier.rawValue else { return nil }
        let item = records[row], value: String
        switch key {
        case "Date": value = item.date.formatted(date: .abbreviated, time: .shortened)
        case "App": value = item.appName
        case "Versions": value = "\(item.oldVersion) → \(item.targetVersion)"
        case "Provider": value = item.provider
        default: value = item.outcome.label
        }
        let field = NSTextField(labelWithString: value); field.lineBreakMode = .byTruncatingTail; field.toolTip = value
        field.font = .systemFont(ofSize: 12)
        if key == "Result" { field.textColor = item.outcome == .failed ? .systemRed : .labelColor }
        return field
    }
    func tableViewSelectionDidChange(_ notification: Notification) {
        guard records.indices.contains(table.selectedRow) else { return }
        let item = records[table.selectedRow]
        details.stringValue = [item.appName, item.bundleIdentifier, item.outcome.label, item.error ?? ""].joined(separator: " · ")
    }
}
