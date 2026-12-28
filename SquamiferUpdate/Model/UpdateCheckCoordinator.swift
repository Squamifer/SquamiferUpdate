//
//  UpdateCheckCoordinator.swift
//  Latest
//
//  Created by Max Langer on 07.04.17.
//  Copyright © 2017 Max Langer. All rights reserved.
//

// Modified for Squamifer Update, 2026-12-28. Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.

import AppKit
import os

/**
 Protocol that defines some methods on reporting the progress of the update checking process.
 */
protocol UpdateCheckProgressReporting : AnyObject {
    
	/// Indicates that the scan process has been started.
	func updateCheckerDidStartScanningForApps(_ updateChecker: UpdateCheckCoordinator)

	/**
	The process of checking apps for updates has started
	- parameter numberOfApps: The number of apps that will be checked
	*/
	func updateChecker(_ updateChecker: UpdateCheckCoordinator, didStartCheckingApps numberOfApps: Int)

	/// Indicates that a single app has been checked.
	func updateChecker(_ updateChecker: UpdateCheckCoordinator, didCheckApp: App)

	/// Called after the update checker finished checking for updates.
	func updateCheckerDidFinishCheckingForUpdates(_ updateChecker: UpdateCheckCoordinator)
	
}

/**
 UpdateCheckCoordinator handles the logic for checking for updates.
 Each new method of checking for updates should be implemented in its own extension and then included in the `updateMethods` array
 */
class UpdateCheckCoordinator {
    
    typealias UpdateCheckerCallback = (_ app: App.Bundle) -> Void
	
	/// The object holding the apps found by the checker.
	var appProvider: AppProviding {
		return self.dataStore
	}
        
	
	// MARK: - Initialization
	
	/// The shared instance of the update checker.
	static let shared = UpdateCheckCoordinator()
	
	
    static let didFinish = Notification.Name("fr.squamifer.Update.checkFinished")
    private var installationObserver: NSObjectProtocol?
    private var externalObserver: NSObjectProtocol?
    private var pendingExternal: [URL: App.Bundle] = [:]
    var apps: [App] { dataStore.snapshot }
    func snooze(_ app: App, until: Date?) { dataStore.snooze(app, until: until) }
    func acknowledgePublisher(of app: App) { dataStore.acknowledgePublisher(of: app) }
    func refreshTimeSensitiveState() { dataStore.refreshTimeSensitiveState() }
    typealias OperationFactory = (App.Bundle, UpdateRepository?, @escaping UpdateCheckerOperation.UpdateCheckerCompletionBlock) -> Operation?
    private let operationFactory: OperationFactory
    init(dataStore: AppDataStore = AppDataStore(cache: .production(), publishers: PublisherMonitor()), operationFactory: @escaping OperationFactory = { bundle, repository, completion in
        UpdateCheckCoordinator.operation(forChecking: bundle, repository: repository, completion: completion)
    }) {
        self.dataStore = dataStore; self.operationFactory = operationFactory
        installationObserver = NotificationCenter.default.addObserver(forName: .squamiferDidValidateInstallation, object: nil, queue: nil) { [weak self] notification in
            guard let self, let bundle = notification.object as? App.Bundle else { return }
            self.dataStore.refresh(bundle)
            self.runUpdateCheck(on: [bundle])
        }
        externalObserver = NotificationCenter.default.addObserver(forName: .squamiferExternalUpdateRequested, object: nil, queue: .main) { [weak self] notification in
            guard let bundle = notification.object as? App.Bundle else { return }
            self?.pendingExternal[bundle.identifier] = bundle
        }
    }
    /// Re-read only handed-off bundles. Directory monitoring handles installations that finish later.
    func applicationDidBecomeActive() {
        refreshTimeSensitiveState()
        let urls = Array(pendingExternal.keys)
        pendingExternal.removeAll()
        guard !urls.isEmpty else { return }
        refresh(urls: urls)
    }
    func refresh(_ app: App) { refresh(urls: [app.identifier]) }
    private func refresh(urls: [URL]) {
        DispatchQueue.global(qos: .utility).async {
            let bundles = urls.compactMap { BundleCollector.bundle(forAppAt: $0) }
            bundles.forEach { self.dataStore.refresh($0) }
            self.runUpdateCheck(on: bundles)
        }
    }
    deinit {
        if let externalObserver { NotificationCenter.default.removeObserver(externalObserver) }
        if let installationObserver { NotificationCenter.default.removeObserver(installationObserver) } }

	// MARK: - Update Checking
	
	/// Whether the checker is currently waiting for the initial update check.
	private var waitForInitialCheck = true

	/// The delegate for the progress of the entire update checking progress
    weak var progressDelegate : UpdateCheckProgressReporting?
	
	/// The library containing all bundles loaded from disk.
	private lazy var library: AppLibrary = {
		return AppLibrary { bundles in
			// Set new bundles and check for updates
			let newApps = self.dataStore.set(appBundles: Set(bundles))
			self.runUpdateCheck(on: newApps.map({ $0.bundle }), fullCheck: false)
		}
	}()
	
	/// The data store updated apps should be passed to
	private let dataStore: AppDataStore

    // Keep progress lifecycles ordered when a scan, refresh and post-install check overlap.
    private let checkBatchQueue = DispatchQueue(label: "fr.squamifer.Update.check-batches", qos: .utility)
    private var pendingBundles: [URL: App.Bundle] = [:]
    private var activeBundles: [URL: App.Bundle] = [:]
    private var pendingFullCheck = false
    private var checking = false
	
	/// The queue to run update checks on.
	private let updateOperationQueue: OperationQueue = {
		let operationQueue = OperationQueue()
		
		// Allow 10 simultaneous updates
		operationQueue.maxConcurrentOperationCount = 10
		
		return operationQueue
	}()
	
	/// Initiate the update check, if not already running.
	func run() {
		self.progressDelegate?.updateCheckerDidStartScanningForApps(self)

		if self.waitForInitialCheck {
			self.waitForInitialCheck = false
			checkBatchQueue.async { self.pendingFullCheck = true }
            self.library.startQuery()
			return
		}

		self.runUpdateCheck(on: self.library.bundles, fullCheck: true)
	}
	

    /// Re-evaluate known applications when a provider becomes available.
    func providerCapabilitiesDidChange() {
        runUpdateCheck(on: dataStore.snapshot.map(\.bundle), fullCheck: true, recheckActiveBundles: true)
    }

    /// Coalesce duplicate refreshes without blocking the scheduler or starting overlapping scans.
    func runUpdateCheck(on bundles: [App.Bundle], fullCheck: Bool = false, recheckActiveBundles: Bool = false) {
        checkBatchQueue.async {
            self.pendingFullCheck = self.pendingFullCheck || fullCheck
            for bundle in bundles {
                if !recheckActiveBundles, let active = self.activeBundles[bundle.identifier], active == bundle,
                   active.modificationDate == bundle.modificationDate, active.bundleIdentifier == bundle.bundleIdentifier, active.source == bundle.source { continue }
                self.pendingBundles[bundle.identifier] = bundle
            }
            if !self.checking { self.startNextBatch() }
        }
    }
    static func requiresRepository(for bundles: [App.Bundle]) -> Bool {
        // Unclassified bundles enter the Homebrew fallback; .homebrew is a result source.
        bundles.contains { $0.source == HomebrewCheckerOperation.sourceType }
    }
    private func startNextBatch() {
        let full = pendingFullCheck; pendingFullCheck = false
        let ages = Dictionary(uniqueKeysWithValues: dataStore.snapshot.map { ($0.identifier, $0.checkedAt ?? .distantPast) })
        // A result can only be stored for a listed application. A check asked for before the first scan is delivered would
        // lose its fastest answers, and that scan would then skip those applications as already being checked.
        let bundles = pendingBundles.values.filter { ages[$0.identifier] != nil }.sorted { (ages[$0.identifier] ?? .distantPast) < (ages[$1.identifier] ?? .distantPast) }
        pendingBundles.removeAll()
        activeBundles = Dictionary(uniqueKeysWithValues: bundles.map { ($0.identifier, $0) })
        checking = true
        let start = Date()
        let repository = Self.requiresRepository(for: bundles) ? UpdateRepository.newRepository() : nil
        let operations = bundles.compactMap { bundle in
            self.operationFactory(bundle, repository) { result in self.didCheck(bundle, result) }
        }
        DispatchQueue.main.async {
            self.progressDelegate?.updateCheckerDidStartScanningForApps(self)
            self.progressDelegate?.updateChecker(self, didStartCheckingApps: operations.count)
        }
        let completion = BlockOperation {
            self.checkBatchQueue.async {
                self.checking = false; self.activeBundles.removeAll()
                let duration = Date().timeIntervalSince(start)
                Logger(subsystem: "fr.squamifer.Update", category: "scanner").notice("check.finish apps=\(operations.count) seconds=\(duration)")
                DispatchQueue.main.async {
                    if full { UserDefaults.standard.set(Date(), forKey: "LastFullCheck") }
                    self.progressDelegate?.updateCheckerDidFinishCheckingForUpdates(self)
                    NotificationCenter.default.post(name: Self.didFinish, object: self)
                }
                if !self.pendingBundles.isEmpty || self.pendingFullCheck { self.startNextBatch() }
            }
        }
        operations.forEach { completion.addDependency($0) }
        updateOperationQueue.addOperations(operations + [completion], waitUntilFinished: false)
    }
    
	/// Callback to notify that an app has been updated.
	private func didCheck(_ bundle: App.Bundle, _ update: Result<App.Update, Error>?) {
		let app = self.dataStore.set(update, for: bundle)
		
		DispatchQueue.main.async {
			self.progressDelegate?.updateChecker(self, didCheckApp: app)
		}
    }
	
}

// MARK: - Update Checking Operations

extension UpdateCheckCoordinator {
	
	/// List of available update checking operations.
	private static var availableOperations: [UpdateCheckerOperation.Type] {
		return [
			AppStoreUpdateCheckerOperation.self,
			SparkleUpdateCheckerOperation.self,
			HomebrewCheckerOperation.self
		]
	}
	
	/// Returns the update source for the app at the given url.
	static func source(forAppAt url: URL) -> App.Source? {
		return self.availableOperations.first { $0.canPerformUpdateCheck(forAppAt: url) }?.sourceType
	}
	
	/// Returns the update check operation for the given app bundle.
	static func operation(forChecking bundle: App.Bundle, repository: UpdateRepository?, completion: @escaping UpdateCheckerOperation.UpdateCheckerCompletionBlock) -> UpdateCheckerOperation? {
		return self.availableOperations.first { $0.sourceType == bundle.source }?.init(with: bundle, repository: repository, completionBlock: completion)
	}
	
}
