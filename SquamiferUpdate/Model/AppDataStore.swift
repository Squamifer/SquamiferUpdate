//
//  AppCollection.swift
//  Latest
//
//  Created by Max Langer on 15.08.18.
//  Copyright © 2018 Max Langer. All rights reserved.
//

// Modified for Squamifer Update, 2026-12-28. Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.

import Foundation

/// An interface for objects providing apps.
protocol AppProviding {
	
	/// Returns a list of apps with available updates that can be updated from within Latest.
	var updatableApps: [App] { get }

	/// Returns the number of apps with updates available.
	func countOfAvailableUpdates(where condition: (App) -> Bool) -> Int
	
	/// The handler for notifying observers about changes to the update state.
	typealias ObserverHandler = (_ newValue: [App]) -> Void

	/// Adds the observer if it is not already registered.
	func addObserver(_ observer: NSObject, handler: @escaping ObserverHandler)
	
	/// Removes the observer.
	func removeObserver(_ observer: NSObject)
	
	/// Sets the ignored state for the given app.
	func setIgnoredState(_ ignored: Bool, for app: App)
    func ignoreVersion(for app: App)
	
}

/// The collection handling app bundles alongside there update representations.
class AppDataStore: AppProviding {
	
	/// The queue on which updates to the collection are being performed.
	private var updateQueue = DispatchQueue(label: "DataStoreQueue")
	
	
    private let defaults: UserDefaults
    private let cache: CheckResultCache?
    private let publishers: PublisherMonitor?
    init(defaults: UserDefaults = .standard, cache: CheckResultCache? = nil, publishers: PublisherMonitor? = nil) { self.defaults = defaults; self.cache = cache; self.publishers = publishers }
    var snapshot: [App] { updateQueue.sync { Array(apps) } }
    private var pendingNotification: DispatchWorkItem?
    deinit { pendingNotification?.cancel() }
    private func scheduleFilterUpdate() {
        pendingNotification?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.notifyObservers(Array(self.apps))
        }
        pendingNotification = work
        updateQueue.asyncAfter(deadline: .now() + .milliseconds(100), execute: work)
    }


	// MARK: - App Providing
	
	/// The collection holding all apps that have been found.
	private(set) var apps = Set<App>() {
		didSet {
			// Schedule an update for observers
			self.scheduleFilterUpdate()
		}
	}
	
	/// A subset of apps that can be updated together. Ignored apps, and apps whose new publisher the user has not seen yet, are not part of this list.
	var updatableApps: [App] {
		updateQueue.sync {
			return self.apps.filter({ $0.updateAvailable && $0.usesBuiltInUpdater && !$0.isIgnored && !$0.isSnoozed && $0.publisherChange == nil })
		}
	}
		
	/// The cached count of apps with updates available
	func countOfAvailableUpdates(where condition: (App) -> Bool) -> Int {
		updateQueue.sync {
			return self.apps.filter({ $0.updateAvailable && !$0.isIgnored && !$0.isSnoozed && condition($0) }).count
		}
	}
	
	/// Updates the store with the given set of app bundles.
	///
	/// It returns a set with matching app objects, containing the given bundles with their associated updates.
	func set(appBundles: Set<App.Bundle>) -> Set<App> {
		defer { inspectPublishers(of: Array(appBundles)) }
		return self.updateQueue.sync {
			let oldApps = self.apps
            let byID = Dictionary(uniqueKeysWithValues: oldApps.map { ($0.identifier, $0) })
			self.apps = Set(appBundles.map({ bundle in
				if let app = byID[bundle.identifier] {
					return app.with(bundle: bundle)
				}
				
				let cached = cache?.preview(for: bundle)
                let remote = cached?.0.remoteVersion
                let ignored = isIdentifierIgnored(bundle.bundleIdentifier) || (remote.map { ignoredVersions[bundle.bundleIdentifier] == Self.versionKey($0) } ?? false)
                return App(bundle: bundle, update: cached.map { .success($0.0) }, isIgnored: ignored, checkedAt: cached?.1, isCachedResult: cached != nil, snoozedUntil: snoozeDate(for: bundle.bundleIdentifier, version: remote))
			}))
			
			return Set(self.apps.filter { app in
                guard let old = byID[app.identifier] else { return true }
                return old.bundle != app.bundle || old.bundle.modificationDate != app.bundle.modificationDate || old.bundle.source != app.bundle.source || old.bundle.bundleIdentifier != app.bundleIdentifier
            })
		}
	}
	
	/// Sets the given update for the given bundle and returns the combined object.
	func set(_ update: Result<App.Update, Error>?, for bundle: App.Bundle) -> App {
		self.updateQueue.sync {
			guard let oldApp = self.apps.first(where: { $0.identifier == bundle.identifier }) else {
                // A scan may remove the app while its network request is finishing.
                return App(bundle: bundle, update: update, isIgnored: false)
            }
            guard oldApp.bundle == bundle, oldApp.bundle.bundleIdentifier == bundle.bundleIdentifier, oldApp.bundle.modificationDate == bundle.modificationDate, oldApp.bundle.source == bundle.source else { return oldApp }
			
            let remote = try? update?.get().remoteVersion
            let ignored = isIdentifierIgnored(bundle.bundleIdentifier) || (remote.map { ignoredVersions[bundle.bundleIdentifier] == Self.versionKey($0) } ?? false)
			let checked = Date()
            if case .success(let result) = update { cache?.record(result, checked: checked) }
            let app = App(bundle: bundle, update: update, isIgnored: ignored, checkedAt: checked, snoozedUntil: snoozeDate(for: bundle.bundleIdentifier, version: remote), publisherChange: oldApp.publisherChange)
			self.update(app)
			
			return app
		}
	}
	
    /// Explicit verified post-install refresh, independent of filesystem watcher delivery.
    func refresh(_ bundle: App.Bundle) {
        updateQueue.sync {
            guard let old = apps.first(where: { $0.identifier == bundle.identifier }) else { return }
            update(old.with(bundle: bundle))
        }
        inspectPublishers(of: [bundle])
    }

    // MARK: - Publishers

    /// Runs beside the update check, which never waits for it.
    private func inspectPublishers(of bundles: [App.Bundle]) {
        publishers?.inspect(bundles) { [weak self] changes in
            guard let self else { return }
            let inspected = Dictionary(bundles.map { ($0.identifier, $0) }) { $1 }
            self.updateQueue.async {
                for app in self.apps where app.publisherChange != changes[app.identifier] {
                    // A newer copy of the application gets its own inspection.
                    guard let bundle = inspected[app.identifier], bundle == app.bundle, bundle.modificationDate == app.bundle.modificationDate else { continue }
                    self.update(app.with(publisherChange: changes[app.identifier]))
                }
            }
        }
    }
    func acknowledgePublisher(of app: App) {
        updateQueue.sync {
            guard let current = apps.first(where: { $0.identifier == app.identifier }), let change = current.publisherChange, change == app.publisherChange else { return }
            publishers?.acknowledge(change, for: current.bundle)
            update(current.with(publisherChange: nil))
        }
    }

	/// Replaces an existing app entry in the data store with the given one.
	private func update(_ app: App) {
		if let oldApp = self.apps.first(where: { $0.identifier == app.identifier }) {
			self.apps.remove(oldApp)
		}
		
		self.apps.insert(app)
	}
	
	
	// MARK: - Ignoring Apps
	
	/// The key for storing a list of ignored apps.
	private static let IgnoredAppsKey = "IgnoredAppsKey"
    private static let IgnoredVersionsKey = "IgnoredVersions"
    private var ignoredVersions: [String: String] { defaults.dictionary(forKey: Self.IgnoredVersionsKey) as? [String: String] ?? [:] }
    private static func versionKey(_ version: Version) -> String {
        (try? JSONEncoder().encode([version.versionNumber, version.buildNumber]).base64EncodedString()) ?? ""
    }
    func ignoreVersion(for app: App) {
        guard let version = app.remoteVersion, app.updateAvailable else { return }
        updateQueue.sync {
            var versions = ignoredVersions; versions[app.bundleIdentifier] = Self.versionKey(version)
            defaults.set(versions, forKey: Self.IgnoredVersionsKey)
            update(app.with(ignoredState: true))
        }
    }

    private func snoozeDate(for identifier: String, version: Version?) -> Date? {
        guard let version, let entry = defaults.dictionary(forKey: "SnoozedUpdates")?[identifier] as? [String: Any],
              entry["version"] as? String == Self.versionKey(version), let date = entry["until"] as? Date, date > Date() else { return nil }
        return date
    }
    func snooze(_ app: App, until: Date?) {
        updateQueue.sync {
            guard let current = apps.first(where: { $0.identifier == app.identifier }) else { return }
            var entries = defaults.dictionary(forKey: "SnoozedUpdates") ?? [:]
            if let until, let version = current.remoteVersion, current.updateAvailable {
                entries[current.bundleIdentifier] = ["version": Self.versionKey(version), "until": until]
            } else { entries.removeValue(forKey: current.bundleIdentifier) }
            defaults.set(entries, forKey: "SnoozedUpdates")
            update(current.with(snoozedUntil: until))
        }
    }
    func refreshTimeSensitiveState() {
        updateQueue.async {
            let expired = self.apps.filter { $0.snoozedUntil != nil && !$0.isSnoozed }
            expired.forEach { self.update($0.with(snoozedUntil: nil)) }
        }
    }

	/// Returns whether the given identifier is marked as ignored.
	private func isIdentifierIgnored(_ identifier: String) -> Bool {
		return self.ignoredAppIdentifiers.contains(identifier)
	}
	
	/// Sets the ignored state of the given app.
	func setIgnoredState(_ ignored: Bool, for app: App) {
        updateQueue.sync {
		var ignoredApps = self.ignoredAppIdentifiers
		
		if ignored {
			ignoredApps.insert(app.bundleIdentifier)
		} else {
			ignoredApps.remove(app.bundleIdentifier)
		}

		defaults.set(Array(ignoredApps), forKey: Self.IgnoredAppsKey)
        var versions = ignoredVersions; versions.removeValue(forKey: app.bundleIdentifier)
        defaults.set(versions, forKey: Self.IgnoredVersionsKey)
			self.update(app.with(ignoredState: ignored))
		}
	}
	
	/// Returns the identifiers of ignored apps.
	private var ignoredAppIdentifiers: Set<String> {
		return Set((defaults.array(forKey: Self.IgnoredAppsKey) as? [String]) ?? [])
	}

		
	// MARK: - Observer Handling
	
	/// A mapping of observers associated with apps.
	private var observers = [NSObject: ObserverHandler]()
	
	/// Adds the observer if it is not already registered.
	func addObserver(_ observer: NSObject, handler: @escaping ObserverHandler) {
		DispatchQueue.main.async {
			guard !self.observers.keys.contains(observer) else { return }
			self.observers[observer] = handler
				
			self.updateQueue.sync {
				// Call handler immediately to propagate initial state
				let apps = Array(self.apps)
				DispatchQueue.main.async {
					handler(apps)
				}
			}
		}
	}
	
	/// Removes the observer.
	func removeObserver(_ observer: NSObject) {
		DispatchQueue.main.async {
			self.observers.removeValue(forKey: observer)
		}
	}
		
	/// Notifies observers about state changes.
	private func notifyObservers(_ apps: [App]) {
		DispatchQueue.main.async {
			self.observers.forEach { (key: NSObject, handler: ObserverHandler) in
				handler(apps)
			}
		}
	}
		
}
