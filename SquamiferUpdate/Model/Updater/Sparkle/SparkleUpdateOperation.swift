//
//  SparkleUpdateOperation.swift
//  Latest
//
//  Created by Max Langer on 01.07.19.
//  Copyright © 2019 Max Langer. All rights reserved.
//

// Modified for Squamifer Update, 2026-09-21. Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.

import AppKit
import Sparkle

/// The operation updating Sparkle apps.
class SparkleUpdateOperation: UpdateOperation, @unchecked Sendable {
	
	/// The updater used to update this app.
	private var updater: SPUUpdater?
	
	// Callback to be called when the operation has been cancelled
	fileprivate var cancellationCallback: (() -> Void)?
	
    private var pendingProgress: DispatchWorkItem?
    private var downloadGeneration = 0

    override func execute() {
        super.execute()
        do {
            guard let originalVersion, let expectedTeamIdentifier else { throw InstallationValidationError.invalidSignature }
            _ = try InstallationValidator.validate(at: appIdentifier, bundleIdentifier: bundleIdentifier, version: originalVersion, teamIdentifier: expectedTeamIdentifier)
        } catch { finish(with: error); return }
        DispatchQueue.main.async {
            guard !self.isCancelled, !self.isFinished else { self.finish(); return }
            guard let bundle = Bundle(url: self.appIdentifier), bundle.bundleIdentifier == self.bundleIdentifier else {
                self.finish(with: UpdateError.updateInfoUnavailable); return
            }
            let updater = SPUUpdater(hostBundle: bundle, applicationBundle: bundle, userDriver: self, delegate: self)
            self.updater = updater
            do { try updater.start() } catch { self.finish(with: error); return }
            guard !self.isCancelled else { self.finish(); return }
            updater.checkForUpdates()
        }
    }
    override func cancel() {
        DispatchQueue.main.async {
            // Once installation has started, wait for Sparkle's actual result.
            if case .installing = self.progressState { return }
            if case .validating = self.progressState { return }
            super.cancel()
            let callback = self.cancellationCallback
            self.cancellationCallback = nil
            callback?()
            self.finish()
        }
    }
    override func finish() {
        guard Thread.isMainThread else { DispatchQueue.main.async { self.finish() }; return }
        guard !isFinished else { return }
        invalidateDownloadProgress()
        cancellationCallback = nil
        updater = nil
        super.finish()
    }
    private func invalidateDownloadProgress() {
        downloadGeneration += 1
        pendingProgress?.cancel()
        pendingProgress = nil
    }

	// MARK: - Downloading
	
	/// The estimated total length of the downloaded app bundle.
	fileprivate var expectedContentLength: UInt64 = 0

	/// The length of already downloaded data.
	fileprivate var receivedLength: UInt64 = 0
	
	
	// MARK: - Installation
	
	/// Whether the app is open.
	fileprivate var isAppOpen = false
	
	/// One instance of the currently updating application.
	fileprivate var runningApplication: NSRunningApplication? {
		return NSWorkspace.shared.runningApplications.first(where: { $0.bundleIdentifier == self.bundleIdentifier && $0.bundleURL?.standardizedFileURL.resolvingSymlinksInPath() == self.appIdentifier.standardizedFileURL.resolvingSymlinksInPath() })
	}

}

// MARK: - Driver Implementation
extension SparkleUpdateOperation: SPUUserDriver {
	
	// MARK: - Preparing Update
	
	func show(_ request: SPUUpdatePermissionRequest, reply: @escaping (SUUpdatePermissionResponse) -> Void) {
		reply(.init(automaticUpdateChecks: false, sendSystemProfile: false))
	}
	
	func showUserInitiatedUpdateCheck(cancellation: @escaping () -> Void) {
		self.progressState = .initializing
        self.cancellationCallback = cancellation
	}
	
	func showUpdateFound(with appcastItem: SUAppcastItem, state: SPUUserUpdateState, reply: @escaping (SPUUserUpdateChoice) -> Void) {
		guard let url = appcastItem.fileURL, NetworkPolicy.isHTTPS(url), !appcastItem.isMajorUpgrade,
              SparkleInstallationPolicy.matches(expected: expectedVersion, displayVersion: appcastItem.displayVersionString, buildVersion: appcastItem.versionString) else {
            reply(.dismiss)
            self.finish(with: UpdateError.custom(title: NSLocalizedString("SparklePlanChangedTitle", comment: "Update changed"), description: NSLocalizedString("SparklePlanChangedMessage", comment: "Refresh before retrying")))
            return
        }
        reply(self.isCancelled ? .dismiss : .install)
	}
		
	func showUpdateNotFoundWithError(_ error: Error, acknowledgement: @escaping () -> Void) {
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
	
	func showUpdateInFocus() {
		// Noop
	}

	func showDownloadInitiated(cancellation: @escaping () -> Void) {
		if self.isCancelled {
			cancellation()
			return
		}

		self.cancellationCallback = cancellation
	}
	
	// MARK: - Downloading Update
	
	func showDownloadDidReceiveExpectedContentLength(_ expectedContentLength: UInt64) {
		// This should be only called once per download. If it Uis called more than once, reset the progress
		self.expectedContentLength = expectedContentLength
		self.receivedLength = 0
		
		self.scheduleProgressHandler()
	}
	
	func showDownloadDidReceiveData(ofLength length: UInt64) {
		self.receivedLength = self.receivedLength.addingReportingOverflow(length).overflow ? UInt64.max : self.receivedLength + length

		// Expected content length may be wrong, adjust if needed
		self.expectedContentLength = max(self.expectedContentLength, self.receivedLength)
		
		self.scheduleProgressHandler()
	}
	
	private func scheduleProgressHandler() {
		guard pendingProgress == nil, !isFinished, !isCancelled else { return }
        let generation = downloadGeneration
        let work = DispatchWorkItem { [weak self] in
            guard let self, generation == self.downloadGeneration, !self.isFinished, !self.isCancelled else { return }
            self.pendingProgress = nil
            self.progressState = .downloading(loadedSize: Int64(clamping: self.receivedLength), totalSize: Int64(clamping: self.expectedContentLength))
        }
        pendingProgress = work
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(100), execute: work)
	}

	
	// MARK: - Installing Update
	
	func showDownloadDidStartExtractingUpdate() {
        invalidateDownloadProgress()
        cancellationCallback = nil
		self.progressState = .extracting(progress: 0)
	}
	
	func showExtractionReceivedProgress(_ progress: Double) {
		self.progressState = .extracting(progress: progress)
	}
	
	func showReady(toInstallAndRelaunch reply: @escaping (SPUUserUpdateChoice) -> Void) {
		// Check whether app is open
		self.isAppOpen = self.runningApplication != nil
		
		reply(self.isCancelled ? .dismiss : .install)
	}
	
	func showInstallingUpdate(withApplicationTerminated applicationTerminated: Bool, retryTerminatingApplication: @escaping () -> Void) {
		self.progressState = .installing
	}
		

	// MARK: - Ignored Methods
	
	func showCanCheck(forUpdates canCheckForUpdates: Bool) {}
	func dismissUserInitiatedUpdateCheck() {}
	func showUpdateReleaseNotes(with downloadData: SPUDownloadData) {}
	func showUpdateReleaseNotesFailedToDownloadWithError(_ error: Error) {}
	func showSendingTerminationSignal() {}
	func dismissUpdateInstallation() {}
	
}

extension SparkleUpdateOperation: SPUUpdaterDelegate {
	
    func updaterShouldRelaunchApplication(_ updater: SPUUpdater) -> Bool { isAppOpen }

	func feedURLString(for updater: SPUUpdater) -> String? {
		// We can try to supply a valid feed as addition to Sparkle's own methods.
		// For some cases (like DevMate) Sparkle fails to retrieve an appcast by itself.
		return Sparke.feedURL(from: updater.hostBundle)?.absoluteString
	}
	
}
