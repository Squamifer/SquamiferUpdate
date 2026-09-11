//
//  AppCollection.swift
//  Latest
//
//  Created by Max Langer on 15.08.18.
//  Copyright © 2018 Max Langer. All rights reserved.
//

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
    init(defaults: UserDefaults = .standard) { self.defaults = defaults }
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
	
	/// A subset of apps that can be updated. Ignored apps are not part of this list.
	var updatableApps: [App] {
		updateQueue.sync {
			return self.apps.filter({ $0.updateAvailable && $0.usesBuiltInUpdater && !$0.isIgnored })
		}
	}
		
	/// The cached count of apps with updates available
	func countOfAvailableUpdates(where condition: (App) -> Bool) -> Int {
		updateQueue.sync {
			return self.apps.filter({ $0.updateAvailable && !$0.isIgnored && condition($0) }).count
		}
	}
	
	/// Updates the store with the given set of app bundles.
	///
	/// It returns a set with matching app objects, containing the given bundles with their associated updates.
	func set(appBundles: Set<App.Bundle>) -> Set<App> {
		self.updateQueue.sync {
			let oldApps = self.apps
			self.apps = Set(appBundles.map({ bundle in
				if let app = oldApps.first(where: { $0.identifier == bundle.identifier }) {
					return app.with(bundle: bundle)
				}
				
				return App(bundle: bundle, update: nil, isIgnored: self.isIdentifierIgnored(bundle.bundleIdentifier))
			}))
			
			return self.apps.subtracting(oldApps)
		}
	}
	
	/// Sets the given update for the given bundle and returns the combined object.
	func set(_ update: Result<App.Update, Error>?, for bundle: App.Bundle) -> App {
		self.updateQueue.sync {
			guard let oldApp = self.apps.first(where: { $0.identifier == bundle.identifier }) else {
                // A scan may remove the app while its network request is finishing.
                return App(bundle: bundle, update: update, isIgnored: false)
            }
            guard oldApp.bundle == bundle else { return oldApp }
			
            let remote = try? update?.get().remoteVersion
            let ignored = isIdentifierIgnored(bundle.bundleIdentifier) || (remote.map { ignoredVersions[bundle.bundleIdentifier] == Self.versionKey($0) } ?? false)
			let app = App(bundle: bundle, update: update, isIgnored: ignored)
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
