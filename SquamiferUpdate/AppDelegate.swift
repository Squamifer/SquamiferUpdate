//
//  AppDelegate.swift
//  Latest
//
//  Created by Max Langer on 15.02.17.
//  Copyright © 2017 Max Langer. All rights reserved.
//

// Modified for Squamifer Update, 2026-12-28. Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.

import Cocoa
import os

@main
@MainActor class AppDelegate: NSObject, NSApplicationDelegate {
    private var selfUpdater: SelfUpdateController?
    private var activity: BackgroundActivityController?
    private var homebrewSetup: HomebrewSetupController?
    private var mainController: MainWindowController?
    #if DEBUG
    private var previewController: NSWindowController?
    #endif
    private let gitHubUpdater = GitHubUpdateController()

    func applicationDidFinishLaunching(_ aNotification: Notification) {
        GeneralSettingsViewController.applyAppearance()
        mainController = NSApp.windows.compactMap { $0.windowController as? MainWindowController }.first
        // At login, stay out of the way: the first check runs, and the Dock or menu bar icon opens the window.
        finishLaunching(atLogin: LoginItem.opened(by: NSAppleEventManager.shared().currentAppleEvent))
        if NSClassFromString("XCTestCase") == nil && ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil {
            homebrewSetup = .shared
            homebrewSetup?.start()
            activity = BackgroundActivityController()
            activity?.showWindow = { [weak self] in self?.showMainWindow() }
            activity?.showSettings = { [weak self] in self?.showMainWindow(); self?.mainController?.showSettings(nil) }
        }
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--preview-update-interface") { showUpdatePreview() }
        if ProcessInfo.processInfo.arguments.contains("--preview-history-interface") { showHistoryPreview() }
        #endif
        selfUpdater = SelfUpdateController()
        let status = selfUpdater?.isEnabled == true ? "enabled" : "disabled"
        Logger(subsystem: "fr.squamifer.Update", category: "updater").notice("app.launch selfUpdate=\(status, privacy: .public)")
    }

    func applicationWillTerminate(_ aNotification: Notification) {
        Logger(subsystem: "fr.squamifer.Update", category: "updater").notice("app.terminate")
    }

    #if DEBUG
    /// In-memory fixture: no journal writes, provider actions or installed application changes.
    private func showHistoryPreview() {
        let history = HistoryViewController(history: nil)
        let outcomes: [HistoryOutcome] = [.failed, .succeeded, .interrupted, .externalRequested, .cancelled]
        let names = ["Éditeur Photo", "Application exemple", "Notes exemple", "Application App Store", "Téléchargement exemple"]
        let records = outcomes.enumerated().map { index, outcome in
            HistoryEntry(id: UUID(), date: Date().addingTimeInterval(Double(-index * 600)), finishedAt: Date(), appName: names[index], bundleIdentifier: "fr.squamifer.history-fixture.\(index)", oldVersion: "1.4.0", targetVersion: "1.5.0", provider: index == 3 ? "appStore" : "sparkle", outcome: outcome,
                error: index == 0 ? "La connexion a été interrompue.\n" + String(repeating: "Détail de démonstration : le téléchargement n’a pas été terminé.\n", count: 24) + "Fin du diagnostic de démonstration." : nil)
        }
        let window = NSWindow(contentViewController: history)
        window.title = "Aperçu de test — historique fictif"
        window.styleMask = [.titled, .closable, .resizable]
        window.setContentSize(NSSize(width: 700, height: 440)); window.contentMinSize = NSSize(width: 700, height: 440)
        window.center(); history.display(records: records)
        previewController = NSWindowController(window: window); previewController?.showWindow(nil)
    }

    /// Disposable visual fixture; excluded from every Release build and never enqueues an installer.
    private func showUpdatePreview() {
        let detail = ReleaseNotesViewController()
        let bundle = App.Bundle(version: Version(versionNumber: "1.4.0", buildNumber: "140"), name: "Application exemple", bundleIdentifier: "fr.squamifer.visual-fixture", fileURL: URL(fileURLWithPath: "/nonexistent/Squamifer-Visual-Fixture.app"), source: .sparkle)
        let update = App.Update(app: bundle, remoteVersion: Version(versionNumber: "1.5.0", buildNumber: "150"), minimumOSVersion: nil, source: .sparkle, date: Date(), releaseNotes: .html(string: "<p>Une mise à jour pour une application de démonstration.</p><ul><li>Des actions plus claires.</li><li>Une progression lisible à chaque étape.</li></ul>"), updateAction: .builtIn { _ in })
        let window = NSWindow(contentViewController: detail)
        window.title = "Aperçu de test — aucune installation"
        window.styleMask = [.titled, .closable, .resizable]
        window.setContentSize(NSSize(width: 480, height: 590)); window.center()
        window.contentMinSize = NSSize(width: 440, height: 540)
        detail.display(releaseNotesFor: App(bundle: bundle, update: .success(update), isIgnored: false, checkedAt: Date()))
        DispatchQueue.main.async { detail.render(.downloading(loadedSize: 43_000_000, totalSize: 100_000_000)) }
        previewController = NSWindowController(window: window); previewController?.showWindow(nil)
    }
    #endif

    /// Set by a shortcut that must not open the window.
    static var isServingBackgroundIntent = false
    /// Nothing tells an application started for a shortcut apart from one opened in the background, except the
    /// request itself, which follows immediately. Only a launch in the background waits for it.
    private func finishLaunching(atLogin: Bool) {
        guard !atLogin, !NSApp.isActive else { mainController?.finishLaunching(showingWindow: !atLogin); return }
        Task {
            for _ in 0..<20 where !NSApp.isActive && !Self.isServingBackgroundIntent { try? await Task.sleep(for: .milliseconds(50)) }
            mainController?.finishLaunching(showingWindow: NSApp.isActive || !Self.isServingBackgroundIntent)
        }
    }

    func showMainWindow() {
        NSApp.activate(ignoringOtherApps: true)
        mainController?.showWindow(nil)
        mainController?.window?.makeKeyAndOrderFront(nil)
    }
    func applicationDidBecomeActive(_ notification: Notification) {
        UpdateCheckCoordinator.shared.applicationDidBecomeActive()
        Task { await homebrewSetup?.refreshAvailability() }
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { showMainWindow() }; return true
    }

    @IBAction func showSelfUpdateStatus(_ sender: Any?) {
        if selfUpdater?.isEnabled == true { selfUpdater?.checkForUpdates(sender); return }
        gitHubUpdater.check()
    }
	
	func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
		return !UserDefaults.standard.bool(forKey: "MenuBarMode") && UpdateQueue.shared.operationCount == 0
	}
    
}
