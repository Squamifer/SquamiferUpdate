// Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
import AppKit

/// Presentation never restores an installation action from a historical record.
enum HistoryPresentation {
    static func filter(_ entries: [HistoryEntry], query: String, issuesOnly: Bool) -> [HistoryEntry] {
        let words = query.split(whereSeparator: \.isWhitespace).map(String.init)
        return entries.filter { item in
            guard !issuesOnly || item.outcome == .failed || item.outcome == .interrupted else { return false }
            guard !words.isEmpty else { return true }
            let searchable = [item.appName, item.bundleIdentifier, item.provider, item.oldVersion, item.targetVersion, item.outcome.label]
                .joined(separator: " ")
            return words.allSatisfy { searchable.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
        }
    }

    static func details(for item: HistoryEntry) -> String {
        func labelled(_ key: String, _ value: String) -> String {
            NSLocalizedString(key, comment: "History detail") + ": " + DiagnosticRedaction.clean(value)
        }
        var lines = [DiagnosticRedaction.clean(item.appName), labelled("HistoryColumn_Result", item.outcome.label),
            labelled("HistoryColumn_Versions", "\(item.oldVersion) → \(item.targetVersion)")]
        if let error = item.error, !error.isEmpty { lines += ["", DiagnosticRedaction.clean(error)] }
        lines += ["", DiagnosticRedaction.clean(item.bundleIdentifier), labelled("HistoryColumn_Provider", item.provider),
            labelled("HistoryStarted", item.date.formatted(date: .abbreviated, time: .standard))]
        if let finished = item.finishedAt { lines.append(labelled("HistoryFinished", finished.formatted(date: .abbreviated, time: .standard))) }
        return lines.joined(separator: "\n")
    }
}

final class HistoryViewController: NSViewController, NSTableViewDataSource, NSTableViewDelegate, NSSearchFieldDelegate {
    private let history: OperationHistory?
    private let table = NSTableView()
    private let search = NSSearchField()
    private let scope = NSSegmentedControl(labels: [NSLocalizedString("HistoryScopeAll", comment: "All history"), NSLocalizedString("HistoryScopeIssues", comment: "Failed or interrupted")], trackingMode: .selectOne, target: nil, action: nil)
    private let details = NSTextView()
    private let count = NSTextField(labelWithString: "")
    private let warning = NSTextField(wrappingLabelWithString: "")
    private let empty = NSTextField(wrappingLabelWithString: "")
    private var lastColumnFitWidth: CGFloat?
    private var updatingRows = false
    private var detailID: UUID?
    private var records: [HistoryEntry] = []
    private var visibleRecords: [HistoryEntry] = []
    private var observer: NSObjectProtocol?

    init(history: OperationHistory? = .shared) {
        self.history = history
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { history = .shared; super.init(coder: coder) }

    override func loadView() {
        view = NSView()
        let title = NSTextField(labelWithString: WorkspaceRoute.history.title)
        title.font = .systemFont(ofSize: 22, weight: .semibold)
        let subtitle = NSTextField(wrappingLabelWithString: NSLocalizedString("HistoryDescription", comment: "Local history semantics"))
        subtitle.textColor = .secondaryLabelColor
        search.placeholderString = NSLocalizedString("HistorySearch", comment: "Search history")
        search.setAccessibilityLabel(search.placeholderString)
        search.identifier = NSUserInterfaceItemIdentifier("history.search")
        search.delegate = self
        search.sendsSearchStringImmediately = true
        scope.selectedSegment = 0; scope.target = self; scope.action = #selector(filterChanged(_:))
        scope.identifier = NSUserInterfaceItemIdentifier("history.scope")
        scope.setAccessibilityLabel(NSLocalizedString("HistoryFilter", comment: "History filter"))
        let controls = NSStackView(views: [search, scope]); controls.orientation = .horizontal; controls.spacing = 12
        search.setContentHuggingPriority(.defaultLow, for: .horizontal)
        search.widthAnchor.constraint(greaterThanOrEqualToConstant: 220).isActive = true
        scope.setContentHuggingPriority(.required, for: .horizontal)
        scope.setContentCompressionResistancePriority(.required, for: .horizontal)

        let scroll = NSScrollView(); scroll.hasVerticalScroller = true; scroll.hasHorizontalScroller = true; scroll.borderType = .noBorder
        table.delegate = self; table.dataSource = self; table.rowHeight = 38
        table.autoresizingMask = [.width]
        table.usesAlternatingRowBackgroundColors = true; table.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
        table.identifier = NSUserInterfaceItemIdentifier("history.table")
        table.setAccessibilityLabel(WorkspaceRoute.history.title)
        for (key, width) in [("Date", 140.0), ("App", 140.0), ("Versions", 125.0), ("Provider", 85.0), ("Result", 165.0)] {
            let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(key))
            column.title = NSLocalizedString("HistoryColumn_" + key, comment: "History column")
            column.width = width; column.minWidth = key == "Result" ? 130 : 70; table.addTableColumn(column)
        }
        scroll.documentView = table
        let tableArea = NSView()
        scroll.translatesAutoresizingMaskIntoConstraints = false; tableArea.addSubview(scroll)
        NSLayoutConstraint.activate([scroll.leadingAnchor.constraint(equalTo: tableArea.leadingAnchor), scroll.trailingAnchor.constraint(equalTo: tableArea.trailingAnchor),
            scroll.topAnchor.constraint(equalTo: tableArea.topAnchor), scroll.bottomAnchor.constraint(equalTo: tableArea.bottomAnchor),
            tableArea.heightAnchor.constraint(greaterThanOrEqualToConstant: 90)])
        empty.textColor = .secondaryLabelColor; empty.alignment = .center
        empty.translatesAutoresizingMaskIntoConstraints = false; tableArea.addSubview(empty)
        NSLayoutConstraint.activate([empty.centerXAnchor.constraint(equalTo: tableArea.centerXAnchor), empty.centerYAnchor.constraint(equalTo: tableArea.centerYAnchor),
            empty.widthAnchor.constraint(lessThanOrEqualTo: tableArea.widthAnchor, constant: -32)])

        let detailScroll = NSScrollView(); detailScroll.hasVerticalScroller = true; detailScroll.borderType = .bezelBorder
        details.isEditable = false; details.isSelectable = true; details.isRichText = false
        details.font = .systemFont(ofSize: 12); details.textColor = .secondaryLabelColor
        details.textContainerInset = NSSize(width: 8, height: 8)
        details.isVerticallyResizable = true; details.isHorizontallyResizable = false
        details.autoresizingMask = [.width]
        details.textContainer?.widthTracksTextView = true
        details.textContainer?.containerSize = NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude)
        details.identifier = NSUserInterfaceItemIdentifier("history.details")
        details.setAccessibilityLabel(NSLocalizedString("HistoryDetails", comment: "Selected operation details"))
        detailScroll.documentView = details
        detailScroll.heightAnchor.constraint(equalToConstant: 130).isActive = true
        count.font = .systemFont(ofSize: 11); count.textColor = .secondaryLabelColor
        warning.textColor = .systemRed; warning.isSelectable = true; warning.isHidden = true
        warning.identifier = NSUserInterfaceItemIdentifier("history.warning")
        let stack = NSStackView(views: [title, subtitle, controls, warning, tableArea, count, detailScroll])
        stack.orientation = .vertical; stack.alignment = .leading; stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(stack)
        NSLayoutConstraint.activate([stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24), stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24),
            stack.topAnchor.constraint(equalTo: view.topAnchor, constant: 16), stack.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -20)])
        for child in [subtitle, controls, warning, tableArea, count, detailScroll] { child.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true }
        if let history {
            observer = NotificationCenter.default.addObserver(forName: OperationHistory.didChange, object: history, queue: .main) { [weak self] _ in self?.refresh() }
        }
        applyFilter()
        refresh()
    }
    override func viewDidLayout() {
        super.viewDidLayout()
        guard let width = table.enclosingScrollView?.contentSize.width, width > 0,
              lastColumnFitWidth.map({ abs($0 - width) > 0.5 }) ?? true else { return }
        // Fitting may invalidate layout; fit once per viewport width, never once per layout pass.
        lastColumnFitWidth = width
        table.setFrameSize(NSSize(width: width, height: table.frame.height))
        table.sizeToFit()
    }
    deinit { if let observer { NotificationCenter.default.removeObserver(observer) } }

    func refresh() {
        guard isViewLoaded else { return }
        history?.snapshot { [weak self] records, error in self?.display(records: records, error: error) }
    }
    /// Also supports an isolated, read-only Debug preview without touching the journal on disk.
    func display(records: [HistoryEntry], error: String? = nil) {
        loadViewIfNeeded()
        self.records = records
        warning.stringValue = error.map { DiagnosticRedaction.clean($0) } ?? ""
        warning.isHidden = warning.stringValue.isEmpty
        applyFilter()
    }
    func controlTextDidChange(_ obj: Notification) { applyFilter() }
    @objc private func filterChanged(_ sender: Any?) { applyFilter() }

    private func applyFilter() {
        let selectedID = visibleRecords.indices.contains(table.selectedRow) ? visibleRecords[table.selectedRow].id : nil
        visibleRecords = HistoryPresentation.filter(records, query: search.stringValue, issuesOnly: scope.selectedSegment == 1)
        updatingRows = true
        table.reloadData()
        if let selectedID, let row = visibleRecords.firstIndex(where: { $0.id == selectedID }) { table.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false) }
        else { table.deselectAll(nil) }
        updatingRows = false
        table.usesAlternatingRowBackgroundColors = !visibleRecords.isEmpty
        empty.stringValue = NSLocalizedString(records.isEmpty ? "HistoryEmpty" : "HistoryNoResults", comment: "Empty history or filter")
        empty.isHidden = !visibleRecords.isEmpty
        count.stringValue = String(format: NSLocalizedString("HistoryCount", comment: "Visible and total operations"), visibleRecords.count, records.count)
        updateDetails()
    }
    private func updateDetails() {
        let item = visibleRecords.indices.contains(table.selectedRow) ? visibleRecords[table.selectedRow] : nil
        let text = item.map { HistoryPresentation.details(for: $0) } ?? NSLocalizedString("HistorySelectOperation", comment: "Select an operation")
        guard detailID != item?.id || details.string != text else { return }
        detailID = item?.id
        details.string = text
        details.scrollRangeToVisible(NSRange(location: 0, length: 0))
    }
    func numberOfRows(in tableView: NSTableView) -> Int { visibleRecords.count }
    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard visibleRecords.indices.contains(row), let key = tableColumn?.identifier.rawValue else { return nil }
        let item = visibleRecords[row], value: String
        switch key {
        case "Date": value = item.date.formatted(date: .abbreviated, time: .shortened)
        case "App": value = item.appName
        case "Versions": value = "\(item.oldVersion) → \(item.targetVersion)"
        case "Provider": value = item.provider
        default: value = item.outcome.label
        }
        let identifier = NSUserInterfaceItemIdentifier("history.cell." + key)
        let field = tableView.makeView(withIdentifier: identifier, owner: self) as? NSTextField ?? NSTextField(labelWithString: "")
        field.identifier = identifier; field.stringValue = DiagnosticRedaction.clean(value)
        field.lineBreakMode = .byTruncatingTail; field.toolTip = field.stringValue; field.font = .systemFont(ofSize: 12)
        field.textColor = .labelColor
        return field
    }
    func tableViewSelectionDidChange(_ notification: Notification) { if !updatingRows { updateDetails() } }
}
