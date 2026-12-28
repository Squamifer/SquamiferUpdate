//
//  MainWindowController.swift
//  Latest
//
//  Created by Max Langer on 27.02.17.
//  Copyright © 2017 Max Langer. All rights reserved.
//

// Modified for Squamifer Update, 2026-12-28. Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.

import Cocoa

/**
 This class controls the main window of the app. It includes the list of apps that have an update available as well as the release notes for the specific update.
 */
class MainWindowController: NSWindowController, NSMenuItemValidation, NSMenuDelegate, UpdateCheckProgressReporting {
    private var historyWindowController: NSWindowController?
    private var needsInitialSplit = false
    var mainSplitViewController: NSSplitViewController? {
        (contentViewController as? HomebrewSetupRootViewController)?.split ?? (contentViewController as? NSSplitViewController)
    }
    private var inventory: [App] = []
    private var settingsController: NSWindowController?
    private var queueObserver: NSObjectProtocol?
    
	/// Encapsulates the main window items with their according tag identifiers
	private enum MainMenuItem: Int {
		case latest = 0, file, edit, view, window, help
	}
    
    /// The list view holding the apps
    lazy var listViewController : UpdateTableViewController = {
		let splitViewController = self.mainSplitViewController
        guard let firstItem = splitViewController?.splitViewItems[0], let controller = firstItem.viewController as? UpdateTableViewController else {
                return UpdateTableViewController()
        }
		
		// Override sidebar collapsing behavior
		firstItem.canCollapse = false
        
        return controller
    }()
    
    /// The detail view controller holding the release notes
    lazy var releaseNotesViewController : ReleaseNotesViewController = {
        guard let splitViewController = self.mainSplitViewController,
            let secondItem = splitViewController.splitViewItems[1].viewController as? ReleaseNotesViewController else {
                return ReleaseNotesViewController()
        }
        
        return secondItem
    }()
    
    /// The progress indicator showing how many apps have been checked for updates
	lazy var progressIndicator: NSProgressIndicator = {
		let progressIndicator = NSProgressIndicator()
		progressIndicator.controlSize = .small
		progressIndicator.style = .spinning
		
		return progressIndicator
	}()
    
    /// The button that triggers an reload/recheck for updates
    @IBOutlet weak var reloadTouchBarButton: NSButton!
    
    /// The storyboard shows this window just before the application knows how it was opened. Wait for that answer,
    /// so a window that must stay closed never flashes on screen.
    private var isLaunching = true
    override func showWindow(_ sender: Any?) {
        guard !isLaunching else { _ = window; return }
        super.showWindow(sender)
    }
    func finishLaunching(showingWindow: Bool) {
        isLaunching = false
        guard showingWindow, let window else { return }
        // The system shows a launch window without its opening animation.
        let animation = window.animationBehavior; window.animationBehavior = .none
        showWindow(nil)
        window.animationBehavior = animation
    }

    override func windowDidLoad() {
        super.windowDidLoad()
        guard let window, let split = mainSplitViewController else { return }
        window.title = "Squamifer Update"
        window.subtitle = ""
        window.toolbarStyle = .unified
        window.titlebarAppearsTransparent = true
        window.styleMask.insert(.fullSizeContentView)
        window.autorecalculatesKeyViewLoop = true
        window.delegate = self
        // Its frame is saved separately; restoring it would reopen a window left closed at login.
        window.isRestorable = false
        window.contentMinSize = NSSize(width: 820, height: 540)
        let frameName = "MainWindow.macOS27"
        if !window.setFrameUsingName(frameName) { window.setContentSize(NSSize(width: 960, height: 660)); window.center() }
        window.setFrameAutosaveName(frameName)
        let splitName = "MainSplitView.v2.macOS27"
        needsInitialSplit = UserDefaults.standard.object(forKey: "NSSplitView Subview Frames " + splitName) == nil
        split.splitView.autosaveName = splitName
        let listItem = split.splitViewItems[0]
        listItem.canCollapse = false; listItem.canCollapseFromWindowResize = false
        listItem.minimumThickness = 300; listItem.maximumThickness = 420; listItem.preferredThicknessFraction = 0.34
        listItem.titlebarSeparatorStyle = .none
        split.splitViewItems[1].minimumThickness = 440
        split.splitViewItems[1].canCollapse = false
        _ = listViewController.view
        _ = releaseNotesViewController.view
        listViewController.releaseNotesViewController = releaseNotesViewController
        contentViewController = HomebrewSetupRootViewController(split: split, setup: .shared)
        let toolbar = NSToolbar(identifier: "fr.squamifer.Update.macOS27.toolbar")
        toolbar.delegate = self; toolbar.displayMode = .iconOnly
        window.toolbar = toolbar
        NSApp.mainMenu?.item(at: MainMenuItem.view.rawValue)?.submenu?.delegate = self
        if let settingsItem = NSApp.mainMenu?.item(at: MainMenuItem.latest.rawValue)?.submenu?.items.first(where: { $0.keyEquivalent == "," }) {
            settingsItem.target = self; settingsItem.action = #selector(showSettings(_:))
        }
        UpdateCheckCoordinator.shared.progressDelegate = self
        navigate(to: UserDefaults.standard.bool(forKey: "LaunchAllApps") ? .allApps : .updates)
        UpdateCheckCoordinator.shared.appProvider.addObserver(self) { [weak self] apps in
            guard let self else { return }
            self.inventory = apps
            self.listViewController.updateInventory(apps, scanning: self.isRunningUpdateCheck)
            self.window?.toolbar?.validateVisibleItems()
        }
        queueObserver = NotificationCenter.default.addObserver(forName: UpdateQueue.didChange, object: UpdateQueue.shared, queue: .main) { [weak self] _ in
            guard let self else { return }
            self.listViewController.updateInventory(self.inventory, scanning: self.isRunningUpdateCheck)
            self.listViewController.updateTitleAndBatch()
            self.window?.toolbar?.validateVisibleItems()
        }
        if let menu = NSApp.mainMenu?.item(at: MainMenuItem.view.rawValue)?.submenu {
            for route in [WorkspaceRoute.updates, .allApps, .history, .ignored] {
                let item = NSMenuItem(title: route.title, action: #selector(navigateMenu(_:)), keyEquivalent: "\(route.rawValue + 1)")
                item.target = self; item.tag = route.rawValue; menu.addItem(item)
            }
            let export = NSMenuItem(title: NSLocalizedString("DiagnosticAction", comment: "Export diagnostic"), action: #selector(exportDiagnostics(_:)), keyEquivalent: "")
            export.target = self; menu.addItem(export)
        }
        if NSClassFromString("XCTestCase") == nil && ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil { listViewController.checkForUpdates() }
        window.initialFirstResponder = listViewController.tableView
        window.makeFirstResponder(listViewController.tableView)
    }
    deinit {
        if let queueObserver { NotificationCenter.default.removeObserver(queueObserver) }
        UpdateCheckCoordinator.shared.appProvider.removeObserver(self)
    }
    private func navigate(to route: WorkspaceRoute) {
        switch route {
        case .settings: showSettings(nil)
        case .history: showHistory(nil)
        default:
            AppListSettings.shared.scope = route == .allApps ? .allApps : (route == .ignored ? .ignored : .updates)
            listViewController.updateSnapshot()
        }
        window?.toolbar?.validateVisibleItems()
    }
    @objc func showSettings(_ sender: Any?) {
        if settingsController == nil { settingsController = NSStoryboard(name: "Main", bundle: nil).instantiateController(withIdentifier: "SettingsWindow") as? NSWindowController }
        settingsController?.showWindow(self)
    }
    @objc func showHistory(_ sender: Any?) {
        if historyWindowController == nil {
            let window = NSWindow(contentViewController: HistoryViewController())
            window.title = WorkspaceRoute.history.title
            window.styleMask = [.titled, .closable, .resizable, .miniaturizable]
            window.setContentSize(NSSize(width: 820, height: 520))
            window.contentMinSize = NSSize(width: 700, height: 440)
            window.autorecalculatesKeyViewLoop = true
            window.setFrameAutosaveName("HistoryWindow.macOS27")
            window.center()
            historyWindowController = NSWindowController(window: window)
        }
        historyWindowController?.showWindow(self)
    }
    @objc func exportDiagnostics(_ sender: Any?) {
        guard let window else { return }
        DiagnosticExporter.present(apps: inventory, in: window)
    }

    @objc private func navigateMenu(_ sender: NSMenuItem) { if let route = WorkspaceRoute(rawValue: sender.tag) { navigate(to: route) } }
    @objc func updateSelected(_ sender: Any?) {
        listViewController.selectedApps.filter { $0.updateAvailable && $0.usesBuiltInUpdater && !$0.isIgnored && !$0.isSnoozed }.forEach { $0.performUpdate(isBulkUpdate: true) }
    }

    
    // MARK: - Action Methods
    
    /// Reloads the list / checks for updates
    @IBAction func reload(_ sender: Any?) {
        self.listViewController.checkForUpdates()
    }
    
    /// Run only eligible integrated updates; external destinations are individual actions.
    @IBAction func updateAll(_ sender: Any?) {
		let apps = UpdateCheckCoordinator.shared.appProvider.updatableApps
		
		// Iterate all updatable apps and perform update
		apps.forEach({ app in
			if !app.isUpdating {
				app.performUpdate(isBulkUpdate: true)
			}
		})
    }
    	
	@IBAction func performFindPanelAction(_ sender: Any?) {
		self.window?.makeFirstResponder(self.listViewController.searchField)
	}
    
	@IBAction func visitWebsite(_ sender: NSMenuItem?) {
		NSWorkspace.shared.open(URL(string: "https://squamifer.fr")!)
    }
	
	@IBAction func donate(_ sender: NSMenuItem?) {
		NSWorkspace.shared.open(URL(string: "https://squamifer.fr")!)
	}
    
	fileprivate func validate(_ selector: Selector) -> Bool {
		switch selector {
		case #selector(updateAll(_:)):
			hasUpdatesAvailable
		case #selector(reload(_:)):
			!isRunningUpdateCheck
        case #selector(updateSelected(_:)):
            listViewController.selectedApps.contains { $0.updateAvailable && $0.usesBuiltInUpdater && !$0.isIgnored && !$0.isSnoozed }
		default:
			true
		}
	}
	
    
    // MARK: Menu Item

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        guard let action = menuItem.action else {
            return true
        }
        
        switch action {
		// Only allow the find item
		case #selector(performFindPanelAction(_:)):
			return menuItem.tag == 1
        default:
            return validate(action)
        }
    }
    
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.items.forEach { (menuItem) in
			// Sort By menu constructed dynamically
			if menuItem.identifier == NSUserInterfaceItemIdentifier(rawValue: "sortByMenu") {
				menuItem.submenu?.items = sortByMenuItems
			}

            guard let action = menuItem.action else { return }
            
            switch action {
			case #selector(toggleShowInstalledUpdates(_:)):
				menuItem.state = AppListSettings.shared.scope == .allApps ? .on : .off
			case #selector(toggleShowIgnoredUpdates(_:)):
				menuItem.state = AppListSettings.shared.scope == .ignored ? .on : .off
            default:
                ()
            }
		}
    }
	
	private var sortByMenuItems: [NSMenuItem] {
		AppListSettings.SortOptions.allCases.map { order in
			let item = NSMenuItem(title: order.displayName, action: #selector(changeSortOrder), keyEquivalent: "")
			item.representedObject = order
			item.state = AppListSettings.shared.sortOrder == order ? .on : .off
			
			return item
		}
	}
    
    
    // MARK: - Update Checker Progress Delegate
	
	func updateCheckerDidStartScanningForApps(_ updateChecker: UpdateCheckCoordinator) {
		self.isRunningUpdateCheck = true
		
		// Setup indeterminate progress indicator
		self.progressIndicator.isIndeterminate = true
		self.progressIndicator.startAnimation(updateChecker)

		self.window?.toolbar?.validateVisibleItems()
	}
    
    /// This implementation activates the progress indicator, sets its max value and disables the reload button
	func updateChecker(_ updateChecker: UpdateCheckCoordinator, didStartCheckingApps numberOfApps: Int) {
		// Setup progress indicator
		self.progressIndicator.isIndeterminate = false
        self.progressIndicator.doubleValue = 0
		self.progressIndicator.maxValue = Double(max(1, numberOfApps))
	}
    
    /// Update the progress indicator
	func updateChecker(_ updateChecker: UpdateCheckCoordinator, didCheckApp: App) {
		self.progressIndicator.increment(by: 1)
    }
	
	func updateCheckerDidFinishCheckingForUpdates(_ updateChecker: UpdateCheckCoordinator) {
        self.isRunningUpdateCheck = false
        self.progressIndicator.stopAnimation(nil)
        self.window?.toolbar?.validateVisibleItems()
	}
    
	
	// MARK: - Actions
	
	@IBAction func changeSortOrder(_ sender: NSMenuItem?) {
		if let option = sender?.representedObject as? AppListSettings.SortOptions { AppListSettings.shared.sortOrder = option }
	}

	@IBAction func toggleShowInstalledUpdates(_ sender: NSMenuItem?) {
		navigate(to: AppListSettings.shared.scope == .allApps ? .updates : .allApps)
	}
	
	@IBAction func toggleShowIgnoredUpdates(_ sender: NSMenuItem?) {
		navigate(to: AppListSettings.shared.scope == .ignored ? .updates : .ignored)
	}

	
	// MARK: - Accessors
	
	/// Whether there are any updatable apps.
	private var hasUpdatesAvailable: Bool {
		UpdateCheckCoordinator.shared.appProvider.updatableApps.contains { $0.updateAvailable && $0.usesBuiltInUpdater && !$0.isIgnored && !$0.isSnoozed && !$0.isUpdating }
	}
	
	/// Whether an update check is currently running
	private var isRunningUpdateCheck: Bool = false {
		didSet {
			self.reloadTouchBarButton?.isEnabled = !isRunningUpdateCheck
			self.progressIndicator.isHidden = !isRunningUpdateCheck
            listViewController.updateInventory(inventory, scanning: isRunningUpdateCheck)
		}
	}

    
    // MARK: - Private Methods
    	
    private func showReleaseNotes(_ show: Bool, animated: Bool) {
        guard let splitViewController = self.mainSplitViewController else {
            return
        }
        
        let detailItem = splitViewController.splitViewItems[1]
        
        if animated {
            detailItem.animator().isCollapsed = !show
        } else {
            detailItem.isCollapsed = !show
        }
        
        if !show {
            // Deselect current app
            self.listViewController.selectApp(at: nil)
        }
    }
	
}

extension MainWindowController: NSWindowDelegate {
    func windowDidBecomeMain(_ notification: Notification) {
        if needsInitialSplit, let split = mainSplitViewController {
            needsInitialSplit = false
            split.view.layoutSubtreeIfNeeded()
            split.splitView.setPosition(330, ofDividerAt: 0)
        }
    }

	
	@available(macOS, deprecated: 11.0)
	func window(_ window: NSWindow, willPositionSheet sheet: NSWindow, using rect: NSRect) -> NSRect {
		// Always position sheets at the top of the window, ignoring toolbar insets
		return NSRect(x: rect.minX, y: window.frame.height, width: rect.width, height: rect.height)
	}
    
}

extension MainWindowController: NSToolbarItemValidation {
	func validateToolbarItem(_ item: NSToolbarItem) -> Bool {
		guard let action = item.action else { return true }
        let enabled = validate(action)
        (item.view as? NSControl)?.isEnabled = enabled
        return enabled
    }
}
