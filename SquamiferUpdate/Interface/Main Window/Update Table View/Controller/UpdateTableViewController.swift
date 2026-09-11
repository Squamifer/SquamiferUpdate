//
//  ViewController.swift
//  Latest
//
//  Created by Max Langer on 15.02.17.
//  Copyright © 2017 Max Langer. All rights reserved.
//

import Cocoa

/**
 This is the class handling the update process and displaying its results
 */
class UpdateTableViewController: NSViewController, NSMenuItemValidation, NSTableViewDataSource, NSTableViewDelegate, NSMenuDelegate, Observer {

	var id = UUID()

    /// The array holding the apps that have an update available.
	var snapshot: AppListSnapshot = AppListSnapshot(withApps: [], filterQuery: nil) {
		didSet {
			self.updatePlaceholderVisibility()
            if isViewLoaded { updateTitleAndBatch() }
		}
	}

	/// Convenience for accessing apps that should be displayed in the table.
	var apps: [AppListSnapshot.Entry] {
		return self.snapshot.entries
	}

    /// The detail view controller that shows the release notes
    weak var releaseNotesViewController : ReleaseNotesViewController?

    /// The empty state label centered in the list view indicating that no updates are available
    @IBOutlet weak var placeholderLabel: NSTextField!

	/// The label indicating how many updates are available
    @IBOutlet weak var updatesLabel: NSTextField!

    /// The menu displayed on secondary clicks on cells in the list
    @IBOutlet weak var tableViewMenu: NSMenu!

	/// Constraint controlling the top constraint of the table view.
	@IBOutlet weak var topTableConstraint: NSLayoutConstraint!

	/// The currently selected app within the UI.
	var selectedApp: App?
    var selectedApps: [App] { tableView.selectedRowIndexes.compactMap { snapshot.app(at: $0) } }

	/// The index of the currently selected app within the UI.
	var selectedAppIndex: Int? {
		if let app = self.selectedApp {
			return self.snapshot.index(of: app)
		}

		return nil
	}


    // MARK: - View Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()

        if let cell = tableView.makeView(withIdentifier: NSUserInterfaceItemIdentifier(rawValue: "MLMUpdateCellIdentifier"), owner: self) {
            self.tableView.rowHeight = cell.frame.height
        }

        self.tableViewMenu.delegate = self
        self.tableView.menu = self.tableViewMenu

		AppListSettings.shared.add(self, handler: self.updateSnapshot)

		UpdateCheckCoordinator.shared.appProvider.addObserver(self) { newValue in
			self.scheduleTableViewUpdate(with: AppListSnapshot(withApps: newValue, filterQuery: self.snapshot.filterQuery), animated: true)
			self.updateTitleAndBatch()
		}

		self.updatesLabel.isHidden = true

        tableView.allowsMultipleSelection = true
        tableView.setAccessibilityLabel(NSLocalizedString("Nav_allApps", comment: "Installed applications"))
        topTableConstraint.constant = 54
        tableView.enclosingScrollView?.contentInsets = .init()
        searchField.topAnchor.constraint(equalTo: view.topAnchor, constant: 14).isActive = true
        let ignoreVersion = NSMenuItem(title: NSLocalizedString("IgnoreVersionAction", comment: "Ignore only this update"), action: #selector(ignoreVersion(_:)), keyEquivalent: "")
        ignoreVersion.target = self; tableViewMenu.addItem(ignoreVersion)
    }

    override func viewWillAppear() {
        super.viewWillAppear()

		// Setup title
		self.updateTitleAndBatch()

		// Setup search field
		self.view.window?.makeFirstResponder(nil)
	}

	deinit {
		AppListSettings.shared.remove(self)
	}


    // MARK: - TableView Stuff

    /// The table view displaying the list
    @IBOutlet weak var tableView: NSTableView!

	func updateSnapshot() {
		self.scheduleTableViewUpdate(with: self.snapshot.updated(), animated: true)
		self.updateTitleAndBatch()
	}


    // MARK: Table View Delegate

	private func contentCell(for app: App) -> NSView? {
        guard let cell = tableView.makeView(withIdentifier: NSUserInterfaceItemIdentifier(rawValue: "MLMUpdateCellIdentifier"), owner: self) as? UpdateCell else {
            return nil
        }

		// Only update image if needed, as this might result in flicker
		if cell.app != app {
			IconCache.shared.icon(for: app) { (image) in
                if cell.app?.identifier == app.identifier { cell.imageView?.image = image }
			}
		}

		cell.app = app
		cell.filterQuery = self.snapshot.filterQuery

        return cell
	}

	private func headerCell(of section: AppListSnapshot.Section) -> NSView? {
		let view = self.tableView.makeView(withIdentifier: NSUserInterfaceItemIdentifier(rawValue: "MLMUpdateCellSectionIdentifier"), owner: self) as? UpdateGroupCellView

		view?.section = section

		return view
	}

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
		// Ensure the index is valid
		guard row >= 0 && row < self.apps.count else { return nil }

		switch self.apps[row] {
		case .app(let app):
			return self.contentCell(for: app)
		case .section(let section):
			return self.headerCell(of: section)
		}
    }

    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
		// Ensure the index is valid
		guard row >= 0 && row < self.apps.count else { return nil }

		if self.snapshot.isSectionHeader(at: row) {
            return UpdateGroupRowView()
		}

		return nil
    }

    func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat {
		// Ensure the index is valid
		guard row >= 0 && row < self.apps.count else { return -1 }
		return self.snapshot.isSectionHeader(at: row) ? 27 : 65
    }

    func tableView(_ tableView: NSTableView, isGroupRow row: Int) -> Bool {
		// Ensure the index is valid
		guard row >= 0 && row < self.apps.count else { return false }
        return self.snapshot.isSectionHeader(at: row)
    }

    func tableView(_ tableView: NSTableView, rowActionsForRow row: Int, edge: NSTableView.RowActionEdge) -> [NSTableViewRowAction] {
		// Ensure the index is valid
		guard row >= 0 && row < self.apps.count else { return [] }

		// Prevent section headers from displaying row actions
		if self.snapshot.isSectionHeader(at: row) { return [] }

        if edge == .trailing {
			guard let app = self.snapshot.app(at: row) else { return [] }

			// Don't provide an update action if the app has no update available
			if !app.updateAvailable || app.isUpdating || app.capability == .checkOnly || app.capability == .unsupported {
				return []
			}

            let action = NSTableViewRowAction(style: .regular, title: updateTitle(for: app), handler: { (action, row) in
                self.updateApp(atIndex: row)
				tableView.rowActionsVisible = false
            })

			action.image = NSImage(systemSymbolName: "square.and.arrow.down", accessibilityDescription: nil)
			action.backgroundColor = .systemCyan

            return [action]
        } else if edge == .leading {
			let open = NSTableViewRowAction(style: .regular, title: NSLocalizedString("OpenAction", comment: "Action to open a given app.")) { action, row in
				self.openApp(at: row)
				tableView.rowActionsVisible = false
			}
			open.image = NSImage(systemSymbolName: "arrow.up.forward.app", accessibilityDescription: nil)

            let reveal = NSTableViewRowAction(style: .regular, title: NSLocalizedString("RevealAction", comment: "Revea in Finder Row action"), handler: { (action, row) in
                self.showAppInFinder(at: row)
				tableView.rowActionsVisible = false
            })
			reveal.backgroundColor = .systemGray
			reveal.image = NSImage(systemSymbolName: "finder", accessibilityDescription: nil)

            return [open, reveal]
        }

        return []
    }

    func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool {
		// Ensure the index is valid
		guard row >= 0 && row < self.apps.count else { return false }

        return !self.snapshot.isSectionHeader(at: row)
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        let app = snapshot.app(at: tableView.selectedRow)
        selectedApp = app
        releaseNotesViewController?.display(releaseNotesFor: app)
        view.window?.toolbar?.validateVisibleItems()
    }

    // MARK: Table View Data Source

    func numberOfRows(in tableView: NSTableView) -> Int {
		return self.apps.count
    }


	// MARK: Update Scheduling

	/// The next snapshot to be applied to the table view.
	private var newSnapshot: AppListSnapshot?

	/// Whether an table view update is already scheduled.
	private var tableViewUpdateScheduled = false

	/// Whether a table view update is currently ongoing.
	private var tableViewUpdateInProgress = false

	/// Schedules a table view update with the given snapshot.
	func scheduleTableViewUpdate(with snapshot: AppListSnapshot, animated: Bool) {
		self.newSnapshot = snapshot

		if self.tableViewUpdateInProgress {
			self.tableViewUpdateScheduled = true
			return
		}

		if animated {
			if self.tableViewUpdateScheduled {
				return
			}

			self.tableViewUpdateScheduled = true
			self.perform(#selector(updateTableViewAnimated), with: nil, afterDelay: 0.1)
			return
		}

		self.tableViewUpdateScheduled = false
		self.newSnapshot = nil
		self.snapshot = snapshot
		self.tableView.reloadData()

		// Update selected app
		self.ensureSelection()
	}

	@objc func updateTableViewAnimated() {
		guard self.tableViewUpdateScheduled, let snapshot = newSnapshot else {
			return
		}
		self.tableViewUpdateScheduled = false
		self.tableViewUpdateInProgress = true

		let oldSnapshot = self.snapshot
		self.snapshot = snapshot
		self.newSnapshot = nil
		self.updateTableView(with: oldSnapshot, with: self.snapshot)

		// Update selected app
		self.ensureSelection()

		self.tableViewUpdateInProgress = false
		self.updateTableViewAnimated()
	}


    // MARK: - Public Methods

    /// Triggers the update checking mechanism
    func checkForUpdates() {
		UpdateCheckCoordinator.shared.run()
		self.view.window?.makeFirstResponder(self)
    }

    /**
    Selects the app at the given index.
     - parameter index: The index of the given app. If nil, the currently selected app is deselected.
     */
    func selectApp(at index: Int?) {
        guard let index = index, index >= 0, let app = self.snapshot.app(at: index) else {
			self.selectedApp = nil
            self.tableView.deselectAll(nil)
			self.scrubber?.animator().selectedIndex = -1

			// Clear release notes
			if let detailViewController = self.releaseNotesViewController {
				detailViewController.display(releaseNotesFor: nil)
			}

            return
        }

		if self.selectedApp?.identifier == app.identifier && index == self.tableView.selectedRow {
			return
		}

		self.scrubber?.animator().scrollItem(at: index, to: .center)
		self.scrubber?.animator().selectedIndex = index

        self.tableView.selectRowIndexes(IndexSet(integer: index), byExtendingSelection: false)
        self.tableView.scrollRowToVisible(index)

		self.selectedApp = app
		self.releaseNotesViewController?.display(releaseNotesFor: app)
    }


    // MARK: - Menu Item Stuff

	private func rowIndex(forMenuItem menuItem: NSMenuItem?) -> Int {
		guard let app = menuItem?.representedObject as? App, let index = self.snapshot.index(of: app) else { return self.tableView.selectedRow }
		return index
	}

    /// Open a single app
    @IBAction func updateApp(_ sender: NSMenuItem?) {
		self.updateApp(atIndex: self.rowIndex(forMenuItem: sender))
    }

    @objc func ignoreVersion(_ sender: NSMenuItem?) {
        guard let app = snapshot.app(at: rowIndex(forMenuItem: sender)) else { return }
        UpdateCheckCoordinator.shared.appProvider.ignoreVersion(for: app)
    }
	@IBAction func ignoreApp(_ sender: NSMenuItem?) {
		self.setIgnored(true, forAppAt: self.rowIndex(forMenuItem: sender))
	}

	@IBAction func unignoreApp(_ sender: NSMenuItem?) {
		self.setIgnored(false, forAppAt: self.rowIndex(forMenuItem: sender))
	}

	/// Opens the selected app
	@IBAction func openApp(_ sender: NSMenuItem?) {
		self.openApp(at: self.rowIndex(forMenuItem: sender))
	}

    /// Show the bundle of an app in Finder
    @IBAction func showAppInFinder(_ sender: NSMenuItem?) {
        self.showAppInFinder(at: self.rowIndex(forMenuItem: sender))
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        guard let action = menuItem.action else {
            return true
        }

		let index = self.rowIndex(forMenuItem: menuItem)
		guard index >= 0, let app = self.snapshot.app(at: index) else {
			return false
		}

		switch action {
		case #selector(updateApp(_:)):
			menuItem.title = updateTitle(for: app)
			return app.updateAvailable && !app.isUpdating && (app.usesBuiltInUpdater || app.externalUpdaterName != nil)
		case #selector(openApp(_:)), #selector(showAppInFinder(_:)):
            return true
		case #selector(ignoreVersion(_:)):
            return app.updateAvailable && !app.isIgnored
		case #selector(ignoreApp(_:)):
			menuItem.isHidden = app.isIgnored
			return true
		case #selector(unignoreApp(_:)):
			menuItem.isHidden = !app.isIgnored
			return true
        default:
            ()
        }

		return false
    }

    // MARK: Delegate

    func menuNeedsUpdate(_ menu: NSMenu) {
        let row = self.tableView.clickedRow

        guard row != -1, !self.snapshot.isSectionHeader(at: row) else { return }
		menu.items.forEach({ $0.representedObject = self.snapshot.app(at: row) })
    }


	// MARK: - Search

	/// The search field used for filtering apps
	@IBOutlet weak var searchField: NSSearchField!


	// MARK: - Actions

    /// Updates the app at the given index.
    private func updateApp(atIndex index: Int) {
		guard let app = self.app(at: index) else { return }

		// Delay update to improve animations
        DispatchQueue.main.async {
			app.performUpdate()
        }
    }

	/// Sets the ignored state for the app at the given index
	private func setIgnored(_ ignored: Bool, forAppAt index: Int) {
		guard let app = self.app(at: index) else { return }
		UpdateCheckCoordinator.shared.appProvider.setIgnoredState(ignored, for: app)
	}

	/// Opens the app at a given index.
	private func openApp(at index: Int) {
		self.app(at: index)?.open()
	}

    /// Reveals the app at a given index in Finder
    private func showAppInFinder(at index: Int) {
		self.app(at: index)?.showInFinder()
    }

	/// Returns the app at the given index, if available.
	private func app(at index: Int) -> App? {
		guard index >= 0 && index < self.apps.count else {
			return nil
		}

		return self.snapshot.app(at: index)
	}


	// MARK: - Interface Updating

    /// Updates the UI depending on available updates (show empty states or update list)
    private func updatePlaceholderVisibility() {
		// Only show placeholder if there are no apps and also no active search (which might produce an empty list)
		let showPlaceholder = self.apps.isEmpty && self.snapshot.filterQuery == nil

        if showPlaceholder && self.placeholderLabel.isHidden {
            self.tableView.isHidden = true
            self.placeholderLabel.isHidden = false
        } else if !showPlaceholder && !self.placeholderLabel.isHidden {
            self.tableView.isHidden = false
            self.placeholderLabel.isHidden = true
        }
    }

    /// Updates the title in the toolbar ("No / n updates available") and the badge of the app icon
    func updateTitleAndBatch() {
        let summary = AppSummary(snapshot.apps, operationFailures: UpdateQueue.shared.failedIdentifiers)
        NSApplication.shared.dockTile.badgeLabel = summary.updates == 0 ? nil : String(summary.updates)
        let statusText = String(format: NSLocalizedString("WindowSummary", comment: "Update and error counts"), summary.updates, summary.errors)
        placeholderLabel.stringValue = NSLocalizedString(AppListSettings.shared.scope == .ignored ? "IgnoredEmpty" : "UpdatesEmpty", comment: "Empty list")

		self.scrubber?.reloadData()
		self.view.window?.subtitle = statusText
	}

	private func ensureSelection() {
        if let index = tableView.selectedRowIndexes.first { selectedApp = snapshot.app(at: index); releaseNotesViewController?.display(releaseNotesFor: selectedApp) }
        else { selectedApp = nil; releaseNotesViewController?.display(releaseNotesFor: nil) }
	}

	/// Animates changes made to the apps list
	private func updateTableView(with oldSnapshot: AppListSnapshot, with newSnapshot: AppListSnapshot) {
        let identifiers = Set(tableView.selectedRowIndexes.compactMap { oldSnapshot.app(at: $0)?.identifier })
        tableView.reloadData()
        let rows = IndexSet(newSnapshot.entries.indices.filter { index in newSnapshot.app(at: index).map { identifiers.contains($0.identifier) } ?? false })
        tableView.selectRowIndexes(rows, byExtendingSelection: false)
    }

	/// Returns an appropriate title for update actions for the given app.
	private func updateTitle(for app: App) -> String {
		if let externalUpdater = app.externalUpdaterName {
			String(format: NSLocalizedString("ExternalUpdateAction", comment: "Action to update a given app outside of Latest. The placeholder is filled with the name of the external updater. (App Store, App Name)"), externalUpdater)
		} else {
			NSLocalizedString("UpdateAction", comment: "Action to update a given app.")
		}
	}

}
