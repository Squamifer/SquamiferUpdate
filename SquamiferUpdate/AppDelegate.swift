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
class AppDelegate: NSObject, NSApplicationDelegate {

    func applicationDidFinishLaunching(_ aNotification: Notification) {
        GeneralSettingsViewController.applyAppearance()
        Logger(subsystem: "fr.squamifer.Update", category: "updater").notice("app.launch selfUpdate=disabled")
    }

    func applicationWillTerminate(_ aNotification: Notification) {
        Logger(subsystem: "fr.squamifer.Update", category: "updater").notice("app.terminate")
    }

    @IBAction func showSelfUpdateStatus(_ sender: Any?) {
        let alert = NSAlert()
        alert.messageText = NSLocalizedString("SelfUpdateDisabledTitle", comment: "Self update unavailable in development")
        alert.informativeText = NSLocalizedString("SelfUpdateDisabledMessage", comment: "Own signed feed is not configured")
        alert.runModal()
    }
	
	func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
		// Always terminate the app if the main window is closed
		return true
	}
    
}
