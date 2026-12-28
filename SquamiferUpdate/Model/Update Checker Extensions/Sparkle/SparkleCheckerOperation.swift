//
//  SparkleUpdateCheckerOperation.swift
//  Latest
//
//  Created by Max Langer on 03.10.19.
//  Copyright © 2019 Max Langer. All rights reserved.
//

// Modified for Squamifer Update, 2026-12-28. Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.

import Cocoa
import Sparkle

/// The operation for checking for updates for a Sparkle app.
class SparkleUpdateCheckerOperation: StatefulOperation, UpdateCheckerOperation, @unchecked Sendable {
	
	// MARK: - Update Check
	
	static func canPerformUpdateCheck(forAppAt url: URL) -> Bool {
		// Can check for updates if a feed URL is available for the given app
		return Self.feedURL(from: url) != nil
	}

	static var sourceType: App.Source {
		return .sparkle
	}
	
	required init(with app: App.Bundle, repository: UpdateRepository?, completionBlock: @escaping UpdateCheckerCompletionBlock) {
		self.app = app
		self.url = Self.feedURL(from: app.fileURL)
		
		super.init()

		self.completionBlock = { [weak self] in
			guard let self, !self.isCancelled else { return }
			if let update = self.update {
				completionBlock(.success(update))
			} else {
				completionBlock(.failure(self.error ?? UpdateError.updateInfoUnavailable))
			}
		}
	}
	
	/// Returns the Sparkle feed url for the app at the given URL, if available.
	private static func feedURL(from appURL: URL) -> URL? {
		guard let bundle = Bundle(path: appURL.path) else { return nil }
		return Sparke.feedURL(from: bundle)
	}

	/// The bundle to be checked for updates.
	private let app: App.Bundle
	
	/// The url to check for updates.
	private let url: URL?
	
	/// The update fetched during the checking operation.
	fileprivate var update: App.Update?

	/// The updater used to check for updates to this app.
	private var updater: SPUUpdater?
    /// Declared by the installed application; not verified yet.
    var publisherTeam: String?
    private var timeout: DispatchWorkItem?
    private var cancellation: (() -> Void)?

	
	// MARK: - Operation
	
	override func execute() {
		// Gather app and app bundle
		guard let bundle = Bundle(url: self.app.fileURL) else {
			self.finish(with: UpdateError.updateInfoUnavailable)
			return
		}
		
        publisherTeam = InstallationValidator.declaredTeamIdentifier(at: app.fileURL)
		DispatchQueue.main.async { [self] in
			guard !self.isCancelled, !self.isFinished else { self.finish(); return }
            let timeout = DispatchWorkItem { [weak self] in self?.finish(with: URLError(.timedOut)) }
            self.timeout = timeout
            DispatchQueue.main.asyncAfter(deadline: .now() + 60, execute: timeout)
            // Instantiate a new updater that performs the update
			let updater = SPUUpdater(hostBundle: bundle, applicationBundle: Bundle.main, userDriver: self, delegate: self)
			
            self.updater = updater
			do {
				try updater.start()
			} catch let error {
				self.finish(with: error)
                return
			}
			
			updater.checkForUpdates()
			
			self.updater = updater
		}
	}
	
    override func finish() {
        guard Thread.isMainThread else { DispatchQueue.main.async { self.finish() }; return }
        guard !isFinished else { return }
        timeout?.cancel(); timeout = nil
        let cancel = cancellation; cancellation = nil
        updater = nil
        super.finish()
        cancel?()
    }
    override func cancel() { super.cancel(); finish() }

	fileprivate func finish(with appcastItem: SUAppcastItem) {
        guard !isFinished else { return }
		let version = Version(versionNumber: appcastItem.displayVersionString, buildNumber: appcastItem.versionString)
		
		// OS Version
		var minimumOSVersion: OperatingSystemVersion? = nil
		if let minimumVersion = appcastItem.minimumSystemVersion {
			minimumOSVersion = try? OperatingSystemVersion(string: minimumVersion)
		}
		
		// Release Notes
		var releaseNotes: App.Update.ReleaseNotes? = nil
		if let description = appcastItem.itemDescription {
			releaseNotes = .html(string: description)
		} else if let url = appcastItem.releaseNotesURL ?? appcastItem.fullReleaseNotesURL {
			releaseNotes = .url(url: url)
		}
		
        let publicKey = Bundle(url: app.fileURL)?.object(forInfoDictionaryKey: "SUPublicEDKey") as? String
        let archive = appcastItem.fileURL, isMajorUpgrade = appcastItem.isMajorUpgrade, date = appcastItem.date, isCritical = appcastItem.isCriticalUpdate
        let makeUpdate = { [app] (team: String?) -> App.Update in
            let action: App.Update.Action
            if let team, SparkleInstallationPolicy.canInstall(url: archive, publicKey: publicKey, publisherTeam: team, isMajorUpgrade: isMajorUpgrade) {
                action = .builtIn(block: { app in
                    let op = SparkleUpdateOperation(bundleIdentifier: app.bundleIdentifier, appIdentifier: app.identifier)
                    op.expectedVersion = version
                    op.originalVersion = app.version
                    op.provider = .sparkle
                    op.expectedTeamIdentifier = team
                    UpdateQueue.shared.addOperation(op)
                })
            } else {
                action = .external(label: app.name, block: { $0.open() })
            }
            return App.Update(app: app, remoteVersion: version, minimumOSVersion: minimumOSVersion, source: .sparkle, date: date, releaseNotes: releaseNotes, updateAction: action, isCritical: isCritical)
        }
        let candidate = makeUpdate(publisherTeam)
        // Only an installation offered now needs the complete check. It hashes the whole application, so keep it
        // off the main thread. SparkleUpdateOperation repeats it right before and after replacing anything.
        guard candidate.usesBuiltInUpdater, candidate.updateAvailable || candidate.sanitized(for: app).updateAvailable else {
            complete(with: candidate); return
        }
        // The answer has arrived, so the network timeout no longer applies. Until the check ends, the safe action stands.
        timeout?.cancel(); timeout = nil
        self.update = makeUpdate(nil)
        DispatchQueue.global(qos: .utility).async { [self] in
            let verified = try? InstallationValidator.teamIdentifier(at: app.fileURL)
            let update = verified == publisherTeam ? candidate : makeUpdate(nil)
            DispatchQueue.main.async { self.complete(with: update) }
        }
	}

    private func complete(with update: App.Update) {
        guard !isFinished, !isCancelled else { return }
        self.update = update
        DispatchQueue.main.async { self.finish() }
    }
}

// MARK: - Driver Implementation
extension SparkleUpdateCheckerOperation: SPUUserDriver {
	
	// MARK: - Checking for Updates
	
	func show(_ request: SPUUpdatePermissionRequest, reply: @escaping (SUUpdatePermissionResponse) -> Void) {
		reply(.init(automaticUpdateChecks: false, sendSystemProfile: false))
	}
	
	func showUpdateFound(with appcastItem: SUAppcastItem, state: SPUUserUpdateState, reply: @escaping (SPUUserUpdateChoice) -> Void) {
		reply(.dismiss)
        self.finish(with: appcastItem)
	}
		
	func showUpdateNotFoundWithError(_ error: Error, acknowledgement: @escaping () -> Void) {
		let nsError = error as NSError
		if nsError.domain == SUSparkleErrorDomain && nsError.code == SUError.noUpdateError.rawValue, let appcastItem = nsError.userInfo[SPULatestAppcastItemFoundKey] as? SUAppcastItem {
			self.finish(with: appcastItem)
            acknowledgement()
            return
		}
		
		self.finish(with: error)
		acknowledgement()
	}
	
	func showUpdaterError(_ error: Error, acknowledgement: @escaping () -> Void) {
		self.finish(with: error)
		acknowledgement()
	}
	
	func showUpdateInstalledAndRelaunched(_ relaunched: Bool, acknowledgement: @escaping () -> Void) {
		acknowledgement()
		self.finish()
	}

	
	// MARK: - Ignored Methods
	func showUserInitiatedUpdateCheck(cancellation: @escaping () -> Void) { self.cancellation = cancellation }
	func showUpdateReleaseNotes(with downloadData: SPUDownloadData) {}
	func showUpdateReleaseNotesFailedToDownloadWithError(_ error: Error) {}

	func showUpdateInFocus() {}
	func showDownloadInitiated(cancellation: @escaping () -> Void) {}
	func showDownloadDidReceiveExpectedContentLength(_ expectedContentLength: UInt64) {}
	func showDownloadDidReceiveData(ofLength length: UInt64) {}
	private func scheduleProgressHandler() {}
	
	func showDownloadDidStartExtractingUpdate() {}
	func showExtractionReceivedProgress(_ progress: Double) {}
	func showReady(toInstallAndRelaunch reply: @escaping (SPUUserUpdateChoice) -> Void) {}
	func showInstallingUpdate(withApplicationTerminated applicationTerminated: Bool, retryTerminatingApplication: @escaping () -> Void) {}

	func showCanCheck(forUpdates canCheckForUpdates: Bool) {}
	func dismissUserInitiatedUpdateCheck() {}
	func showSendingTerminationSignal() {}
	func dismissUpdateInstallation() {}
	
}

extension SparkleUpdateCheckerOperation: SPUUpdaterDelegate {
	
	func feedURLString(for updater: SPUUpdater) -> String? {
		// We can try to supply a valid feed as addition to Sparkle's own methods.
		// For some cases (like DevMate) Sparkle fails to retrieve an appcast by itself.
		return url?.absoluteString
	}
	
}
