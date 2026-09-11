//
//  GeneralSettingsViewController.swift
//  Latest
//
//  Created by Max Langer on 27.12.24.
//  Copyright © 2024 Max Langer. All rights reserved.
//

import AppKit

/// Controller for settings of the General tab.
class GeneralSettingsViewController: SettingsTabItemViewController {
	override func viewDidLoad() {
		super.viewDidLoad()
		updateInstallHelperBannerVisibility()
	}
	
	// MARK: - Check Includes
	
	/// Whether apps with limited support should be included in the app list.
	@objc var includeAppsWithLimitedSupport: Bool {
		get {
			AppListSettings.shared.includeAppsWithLimitedSupport
		}
		set {
			AppListSettings.shared.includeAppsWithLimitedSupport = newValue
		}
	}
	
	/// Whether apps with no support should be included in the app list.
	@objc var includeUnsupportedApps: Bool {
		get {
			AppListSettings.shared.includeUnsupportedApps
		}
		set {
			AppListSettings.shared.includeUnsupportedApps = newValue
		}
	}
	
	
	// MARK: - Install Helper
	
	@IBOutlet weak var installHelperOptInView: NSView!
    @IBOutlet weak var appStoreExplanation: NSTextField!
    @IBOutlet weak var appStoreInfoButton: NSButton!

	private func updateInstallHelperBannerVisibility() {
        installHelperOptInView.isHidden = false
        appStoreExplanation.stringValue = NSLocalizedString("AppStoreSettingsSummary", comment: "Official updater settings banner")
        appStoreInfoButton.title = NSLocalizedString("LearnMoreAction", comment: "Explain App Store support")
	}
	
	@IBAction func registerInstallHelper(_ sender: Any) {
        let alert = NSAlert()
        alert.messageText = NSLocalizedString("AppStoreSource", comment: "App Store")
        alert.informativeText = NSLocalizedString("AppStoreExternalExplanation", comment: "Official App Store updates")
        alert.runModal()
	}

}
