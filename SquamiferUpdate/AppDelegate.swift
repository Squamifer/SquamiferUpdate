//
//  AppDelegate.swift
//  Latest
//
//  Created by Max Langer on 15.02.17.
//  Copyright © 2017 Max Langer. All rights reserved.
//

import Cocoa
import os

@NSApplicationMain
@MainActor class AppDelegate: NSObject, NSApplicationDelegate {
    private var selfUpdater: SelfUpdateController?
    private let gitHubUpdater = GitHubUpdateController()

    func applicationDidFinishLaunching(_ aNotification: Notification) {
        GeneralSettingsViewController.applyAppearance()
        selfUpdater = SelfUpdateController()
        let status = selfUpdater?.isEnabled == true ? "enabled" : "disabled"
        Logger(subsystem: "fr.squamifer.Update", category: "updater").notice("app.launch selfUpdate=\(status, privacy: .public)")
    }

    func applicationWillTerminate(_ aNotification: Notification) {
        Logger(subsystem: "fr.squamifer.Update", category: "updater").notice("app.terminate")
    }

    @IBAction func showSelfUpdateStatus(_ sender: Any?) {
        if selfUpdater?.isEnabled == true { selfUpdater?.checkForUpdates(sender); return }
        gitHubUpdater.check()
    }
	
	func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
		// Always terminate the app if the main window is closed
		return true
	}
    
}
