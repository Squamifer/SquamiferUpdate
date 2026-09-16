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
        configureSettings()
		updateInstallHelperBannerVisibility()
	}
    private func configureSettings() {
        let root = NSView(frame: NSRect(x: 0, y: 0, width: 490, height: 350))
        view = root
        let appearanceLabel = NSTextField(labelWithString: NSLocalizedString("AppearanceSetting", comment: "App appearance"))
        let appearance = NSSegmentedControl(labels: ["AppearanceSystem", "AppearanceLight", "AppearanceDark"].map { NSLocalizedString($0, comment: "Appearance choice") }, trackingMode: .selectOne, target: self, action: #selector(changeAppearance(_:)))
        appearance.selectedSegment = UserDefaults.standard.integer(forKey: "AppearancePreference")
        let launchLabel = NSTextField(labelWithString: NSLocalizedString("LaunchViewSetting", comment: "Initial navigation"))
        let launch = NSPopUpButton(); launch.addItems(withTitles: [WorkspaceRoute.updates.title, WorkspaceRoute.allApps.title]); launch.selectItem(at: UserDefaults.standard.bool(forKey: "LaunchAllApps") ? 1 : 0)
        launch.target = self; launch.action = #selector(changeLaunchView(_:))
        let motion = NSButton(checkboxWithTitle: NSLocalizedString("ListMotionSetting", comment: "Animate filter changes"), target: self, action: #selector(changeListMotion(_:)))
        motion.state = ListMotionPreference.isEnabled ? .on : .off
        motion.identifier = .init("settings.listMotion")
        let motionHint = NSTextField(wrappingLabelWithString: NSLocalizedString("ListMotionHint", comment: "Animation and performance"))
        motionHint.font = .systemFont(ofSize: 11); motionHint.textColor = .secondaryLabelColor
        let separator = NSBox(); separator.boxType = .separator
        let explanation = NSTextField(wrappingLabelWithString: ""); explanation.textColor = .secondaryLabelColor
        let info = NSButton(title: "", target: self, action: #selector(registerInstallHelper(_:)))
        let banner = NSStackView(views: [explanation, info]); banner.orientation = .vertical; banner.alignment = .leading; banner.spacing = 10
        let stack = NSStackView(views: [appearanceLabel, appearance, launchLabel, launch, motion, motionHint, separator, banner]); stack.orientation = .vertical; stack.alignment = .leading; stack.spacing = 10
        stack.setCustomSpacing(16, after: appearance); stack.setCustomSpacing(16, after: launch)
        stack.translatesAutoresizingMaskIntoConstraints = false; root.addSubview(stack)
        let trailing = stack.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -20), bottom = stack.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -20)
        NSLayoutConstraint.activate([stack.topAnchor.constraint(equalTo: root.topAnchor, constant: 20), stack.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 20), trailing, bottom,
            explanation.widthAnchor.constraint(equalToConstant: 440), motionHint.widthAnchor.constraint(equalTo: stack.widthAnchor), separator.widthAnchor.constraint(equalTo: stack.widthAnchor)])
        animatingTrailingConstraint = trailing; animatingBottomConstraint = bottom
        installHelperOptInView = banner; appStoreExplanation = explanation; appStoreInfoButton = info
    }
    @objc private func changeAppearance(_ sender: NSSegmentedControl) {
        UserDefaults.standard.set(sender.selectedSegment, forKey: "AppearancePreference"); Self.applyAppearance()
    }
    static func applyAppearance() {
        switch UserDefaults.standard.integer(forKey: "AppearancePreference") {
        case 1: NSApp.appearance = NSAppearance(named: .aqua)
        case 2: NSApp.appearance = NSAppearance(named: .darkAqua)
        default: NSApp.appearance = nil
        }
    }
    @objc private func changeLaunchView(_ sender: NSPopUpButton) { UserDefaults.standard.set(sender.indexOfSelectedItem == 1, forKey: "LaunchAllApps") }
    @objc private func changeListMotion(_ sender: NSButton) { ListMotionPreference.isEnabled = sender.state == .on }
	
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
