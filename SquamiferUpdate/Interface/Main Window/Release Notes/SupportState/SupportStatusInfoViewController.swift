//
//  SupportStatusInfoViewController.swift
//  Latest
//
//  Created by Max Langer on 15.02.25.
//  Copyright © 2025 Max Langer. All rights reserved.
//

import Cocoa

/// View explaining the support state of the given app.
class SupportStatusInfoViewController: NSViewController {
	
	/// The app for which the support state is explained.
	var app: App? {
		didSet {
			guard isViewLoaded else { return }
			updateUI()
		}
	}
	

	// MARK: - Interface
	
	@IBOutlet private weak var statusImageView: NSImageView!
	@IBOutlet private weak var titleLabel: NSTextField!
	@IBOutlet private weak var descriptionLabel: NSTextField!
	
	@IBOutlet private weak var reportIssueButton: NSButton!
	
	override func viewDidLoad() {
		super.viewDidLoad()
		
		updateUI()
	}
	
	private func updateUI() {
		guard let app else { return }
		
		statusImageView.image = app.capability.statusImage
		titleLabel.stringValue = app.capability.label
		
        if app.source == .appStore {
            descriptionLabel.stringValue = NSLocalizedString("AppStoreExternalExplanation", comment: "External App Store updates")
            reportIssueButton.isHidden = true
            return
        }
        descriptionLabel.stringValue = app.capability.explanation
        reportIssueButton.isHidden = true
	}
	
	// MARK: - Actions
	
	/// Opens the issue page on GitHub.
	@IBAction func reportIssue(_ sender: NSButton) {
		NSWorkspace.shared.open(URL(string: "https://squamifer.fr")!)
	}
}
