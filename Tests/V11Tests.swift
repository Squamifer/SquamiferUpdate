// Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
import AppKit
import XCTest
@testable import SquamiferUpdate

final class V11Tests: XCTestCase {
    private var root: URL!
    private var defaults: UserDefaults!
    private var suite: String!
    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("Squamifer-V11-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        suite = "fr.squamifer.tests." + UUID().uuidString
        defaults = UserDefaults(suiteName: suite)!
    }
    override func tearDownWithError() throws {
        defaults.removePersistentDomain(forName: suite)
        try FileManager.default.removeItem(at: root)
    }
    private func bundle(version: String = "1", identifier: String = "fr.fixture.v11", source: App.Source = .sparkle) -> App.Bundle {
        App.Bundle(version: Version(versionNumber: version, buildNumber: nil), name: "Fixture", bundleIdentifier: identifier, fileURL: root.appendingPathComponent("Fixture.app"), source: source)
    }
    private func update(_ bundle: App.Bundle, remote: String = "2", action: App.Update.Action = .checkOnly) -> App.Update {
        App.Update(app: bundle, remoteVersion: Version(versionNumber: remote, buildNumber: nil), minimumOSVersion: nil, source: bundle.source, date: nil, releaseNotes: nil, updateAction: action)
    }
    func testCacheSurvivesRelaunchWithoutRestoringInstallerAuthority() throws {
        let url = root.appendingPathComponent("results.json"), bundle = bundle()
        let cache = CheckResultCache(url: url)
        cache.record(update(bundle, action: .builtIn { _ in XCTFail("A cache must never execute an installer") }), checked: Date())
        cache.flush()
        let store = AppDataStore(defaults: defaults, cache: CheckResultCache(url: url))
        _ = store.set(appBundles: [bundle])
        let app = try XCTUnwrap(store.snapshot.first)
        XCTAssertTrue(app.isCachedResult); XCTAssertTrue(app.updateAvailable)
        XCTAssertFalse(app.usesBuiltInUpdater); XCTAssertTrue(store.updatableApps.isEmpty)
        XCTAssertEqual(UpdateActionPresentation(app: app).action, .refresh)
        app.performUpdate()
        _ = store.set(.success(update(bundle, action: .builtIn { _ in })), for: bundle)
        XCTAssertFalse(try XCTUnwrap(store.snapshot.first).isCachedResult)
        XCTAssertEqual(store.updatableApps.count, 1)
    }
    func testCacheRejectsChangedIdentityVersionSourceAndExpiredOrFutureDates() {
        let cache = CheckResultCache(url: root.appendingPathComponent("results.json")), original = bundle()
        let now = Date()
        cache.record(update(original), checked: now)
        XCTAssertNotNil(cache.preview(for: original, now: now))
        XCTAssertNil(cache.preview(for: bundle(version: "2"), now: now))
        XCTAssertNil(cache.preview(for: bundle(identifier: "other"), now: now))
        XCTAssertNil(cache.preview(for: bundle(source: .appStore), now: now))
        XCTAssertNil(cache.preview(for: original, now: now.addingTimeInterval(CheckResultCache.maximumAge)))
        XCTAssertNil(cache.preview(for: original, now: now.addingTimeInterval(-1)))
    }
    func testCacheRejectsCorruptAndOversizedFiles() throws {
        let url = root.appendingPathComponent("results.json")
        try Data("malformed".utf8).write(to: url)
        XCTAssertNil(CheckResultCache(url: url).preview(for: bundle()))
        try Data(repeating: 65, count: 2_097_153).write(to: url)
        XCTAssertNil(CheckResultCache(url: url).preview(for: bundle()))
    }
    func testChangedBundleDropsStaleInstallerClosure() {
        let original = bundle()
        let app = App(bundle: original, update: .success(update(original, action: .builtIn { _ in XCTFail() })), isIgnored: false, checkedAt: Date())
        let changed = app.with(bundle: bundle(version: "3"))
        XCTAssertFalse(changed.hasUpdateInformation); XCTAssertFalse(changed.usesBuiltInUpdater); XCTAssertNil(changed.checkedAt)
        changed.performUpdate()
    }
    func testSnoozeExcludesBatchAndUpdateListPersistsAndEndsForNewVersion() throws {
        let store = AppDataStore(defaults: defaults), bundle = bundle()
        _ = store.set(appBundles: [bundle])
        let app = store.set(.success(update(bundle, action: .builtIn { _ in XCTFail() })), for: bundle)
        store.snooze(app, until: Date().addingTimeInterval(86_400))
        let snoozed = try XCTUnwrap(store.snapshot.first)
        XCTAssertTrue(snoozed.isSnoozed); XCTAssertFalse(snoozed.isIgnored)
        XCTAssertTrue(store.updatableApps.isEmpty); XCTAssertEqual(AppSummary(store.snapshot).updates, 0)
        XCTAssertFalse(AppListSnapshot(withApps: store.snapshot, filterQuery: nil, scope: .updates).entries.contains { if case .app = $0 { return true }; return false })
        XCTAssertTrue(AppListSnapshot(withApps: store.snapshot, filterQuery: nil, scope: .allApps).contains(snoozed))
        let restored = AppDataStore(defaults: defaults)
        _ = restored.set(appBundles: [bundle])
        XCTAssertTrue(restored.set(.success(update(bundle)), for: bundle).isSnoozed)
        XCTAssertFalse(restored.set(.success(update(bundle, remote: "3")), for: bundle).isSnoozed)
        store.snooze(snoozed, until: Date().addingTimeInterval(-1))
        XCTAssertFalse(try XCTUnwrap(store.snapshot.first).isSnoozed)
        XCTAssertEqual(store.updatableApps.count, 1)
    }
    func testNotificationsDeduplicateVersionsAndExcludeCacheIgnoredAndSnoozed() {
        let bundle = bundle(), update = update(bundle)
        var ledger = UpdateNotificationLedger()
        let live = App(bundle: bundle, update: .success(update), isIgnored: false)
        XCTAssertEqual(ledger.newUpdates(in: [live]).count, 1)
        XCTAssertTrue(ledger.newUpdates(in: [live]).isEmpty)
        var restored = UpdateNotificationLedger(seen: ledger.seen)
        XCTAssertTrue(restored.newUpdates(in: [live]).isEmpty)
        XCTAssertTrue(UpdateNotificationLedger().seen.isEmpty)
        for app in [App(bundle: bundle, update: .success(update), isIgnored: true), App(bundle: bundle, update: .success(update), isIgnored: false, isCachedResult: true), live.with(snoozedUntil: Date().addingTimeInterval(60))] {
            var isolated = UpdateNotificationLedger()
            XCTAssertTrue(isolated.newUpdates(in: [app]).isEmpty)
        }
        let newer = App(bundle: bundle, update: .success(self.update(bundle, remote: "3")), isIgnored: false)
        XCTAssertEqual(restored.newUpdates(in: [newer]).count, 1)
    }
    func testScheduleIsOptInAndHandlesWakeAndClockChanges() {
        let now = Date()
        XCTAssertFalse(CheckFrequency.manual.isDue(last: nil, now: now))
        XCTAssertFalse(CheckFrequency.daily.isDue(last: now.addingTimeInterval(-86_399), now: now))
        XCTAssertTrue(CheckFrequency.daily.isDue(last: now.addingTimeInterval(-86_400), now: now))
        XCTAssertFalse(CheckFrequency.weekly.isDue(last: now.addingTimeInterval(-86_400), now: now))
        XCTAssertTrue(CheckFrequency.weekly.isDue(last: now.addingTimeInterval(-7 * 86_400), now: now))
        XCTAssertTrue(CheckFrequency.daily.isDue(last: now.addingTimeInterval(100), now: now))
    }
    func testSignedSelfUpdateRequiresOwnKeyAndSignedFeedPolicy() {
        var info: [String: Any] = ["CFBundleIdentifier": "fr.squamifer.Update", "SquamiferSelfUpdateEnabled": "YES", "SUFeedURL": SelfUpdateConfiguration.feed, "SUPublicEDKey": SelfUpdateConfiguration.publicKey, "SURequireSignedFeed": true, "SUVerifyUpdateBeforeExtraction": true, "SUSignedFeedFailureExpirationInterval": 0]
        XCTAssertTrue(SelfUpdateConfiguration.canEnable(info))
        info["SUPublicEDKey"] = Data(repeating: 1, count: 32).base64EncodedString()
        XCTAssertFalse(SelfUpdateConfiguration.canEnable(info))
        info["SUPublicEDKey"] = SelfUpdateConfiguration.publicKey
        info["SURequireSignedFeed"] = false
        XCTAssertFalse(SelfUpdateConfiguration.canEnable(info))
    }
    @MainActor func testCachedDetailShowsDateAndVerificationAction() throws {
        let bundle = bundle()
        let controller = ReleaseNotesViewController()
        controller.display(releaseNotesFor: App(bundle: bundle, update: .success(update(bundle)), isIgnored: false, checkedAt: Date(), isCachedResult: true))
        func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
        let views = descendants(controller.view)
        XCTAssertEqual((views.first { $0.identifier?.rawValue == "detail.primaryAction" } as? NSButton)?.title, NSLocalizedString("CheckAgainAction", comment: ""))
        let freshness = try XCTUnwrap(views.first { $0.identifier?.rawValue == "detail.freshness" } as? NSTextField)
        XCTAssertFalse(freshness.isHidden); XCTAssertTrue(freshness.stringValue.contains(NSLocalizedString("CachedResultLabel", comment: "")))
    }
    @MainActor func testProgressStagesDisableUnsafeCancellationAndResetOnSelection() throws {
        let controller = ReleaseNotesViewController(), bundle = bundle()
        controller.display(releaseNotesFor: App(bundle: bundle, update: .success(update(bundle, action: .builtIn { _ in })), isIgnored: false))
        func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
        let views = descendants(controller.view)
        let action = try XCTUnwrap(views.first { $0.identifier?.rawValue == "detail.primaryAction" } as? NSButton)
        let progress = try XCTUnwrap(views.first { $0.identifier?.rawValue == "detail.progress" } as? NSProgressIndicator)
        let label = try XCTUnwrap(views.first { $0.identifier?.rawValue == "detail.progressLabel" } as? NSTextField)
        controller.render(.downloading(loadedSize: 40, totalSize: 100))
        XCTAssertEqual(progress.doubleValue, 0.4); XCTAssertFalse(progress.isHidden); XCTAssertTrue(action.isEnabled)
        XCTAssertEqual(action.title, NSLocalizedString("CancelAction", comment: "")); XCTAssertTrue(label.stringValue.contains("40 %"))
        controller.render(.installing); XCTAssertFalse(action.isEnabled)
        controller.render(.validating); XCTAssertFalse(action.isEnabled)
        controller.render(.none)
        XCTAssertEqual((views.first { $0.identifier?.rawValue == "detail.status" } as? NSTextField)?.stringValue, NSLocalizedString("AvailableStatus", comment: ""))
        controller.render(.error(URLError(.networkConnectionLost)))
        XCTAssertEqual(action.title, NSLocalizedString("RetryAction", comment: "")); XCTAssertTrue(action.isEnabled)
        controller.display(releaseNotesFor: App(bundle: bundle, update: nil, isIgnored: false))
        XCTAssertTrue(progress.isHidden); XCTAssertTrue(label.isHidden)
    }
    func testSnoozeExpiryCanNotifyAgain() {
        let bundle = bundle(), result = update(bundle)
        let app = App(bundle: bundle, update: .success(result), isIgnored: false)
        var ledger = UpdateNotificationLedger()
        XCTAssertEqual(ledger.newUpdates(in: [app]).count, 1)
        XCTAssertTrue(ledger.newUpdates(in: [app.with(snoozedUntil: Date().addingTimeInterval(30))]).isEmpty)
        XCTAssertEqual(ledger.newUpdates(in: [app.with(snoozedUntil: Date().addingTimeInterval(-1))]).count, 1)
        XCTAssertTrue(ledger.newUpdates(in: [app]).isEmpty)
    }

    func testUnclassifiedBundlesStillLoadHomebrewCatalogue() {
        XCTAssertTrue(UpdateCheckCoordinator.requiresRepository(for: [bundle(source: .none)]))
        XCTAssertFalse(UpdateCheckCoordinator.requiresRepository(for: [bundle(source: .sparkle), bundle(source: .appStore)]))
    }
    func testProviderReadinessRechecksActiveBundlesOnceAfterTheirBatch() async throws {
        let store = AppDataStore(defaults: defaults)
        let candidate = bundle(identifier: "fr.fixture.candidate")
        let blocker = App.Bundle(version: Version(versionNumber: "1", buildNumber: nil), name: "Blocker", bundleIdentifier: "fr.fixture.blocker", fileURL: root.appendingPathComponent("Blocker.app"), source: .sparkle)
        _ = store.set(appBundles: [candidate, blocker])
        let checkedUnavailable = expectation(description: "Candidate checked before provider readiness")
        let holdingBatch = expectation(description: "Other operation keeps original batch active")
        let finishedBatches = expectation(description: "Original and follow-up batches finished")
        finishedBatches.expectedFulfillmentCount = 2
        let fixture = ProviderRefreshFixture()
        defer { fixture.release.signal() }
        let coordinator = UpdateCheckCoordinator(dataStore: store) { bundle, _, completion in
            BlockOperation {
                let attempt = fixture.record(bundle.identifier)
                if bundle.identifier == blocker.identifier && attempt == 1 {
                    holdingBatch.fulfill()
                    guard fixture.release.wait(timeout: .now() + 5) == .success else { XCTFail("Fixture batch was not released"); return }
                }
                let action: App.Update.Action = attempt == 1 ? .checkOnly : .builtIn { _ in XCTFail("Never update a real application") }
                completion(.success(App.Update(app: bundle, remoteVersion: Version(versionNumber: "2", buildNumber: nil), minimumOSVersion: nil, source: bundle.source, date: nil, releaseNotes: nil, updateAction: action)))
                if bundle.identifier == candidate.identifier && attempt == 1 { checkedUnavailable.fulfill() }
            }
        }
        let observer = NotificationCenter.default.addObserver(forName: UpdateCheckCoordinator.didFinish, object: nil, queue: .main) { note in
            if let checked = note.object as? UpdateCheckCoordinator, checked === coordinator { finishedBatches.fulfill() }
        }
        defer { NotificationCenter.default.removeObserver(observer) }
        coordinator.runUpdateCheck(on: [candidate, blocker])
        await fulfillment(of: [checkedUnavailable, holdingBatch], timeout: 3)
        XCTAssertFalse(try XCTUnwrap(store.snapshot.first { $0.identifier == candidate.identifier }).usesBuiltInUpdater)
        coordinator.runUpdateCheck(on: [candidate, blocker]) // Ordinary duplicates remain coalesced.
        coordinator.providerCapabilitiesDidChange()
        coordinator.providerCapabilitiesDidChange() // Repeated readiness requests share one follow-up.
        XCTAssertEqual(fixture.count(candidate.identifier), 1)
        fixture.release.signal()
        await fulfillment(of: [finishedBatches], timeout: 3)
        XCTAssertEqual(fixture.count(candidate.identifier), 2)
        XCTAssertEqual(fixture.count(blocker.identifier), 2)
        XCTAssertTrue(try XCTUnwrap(store.snapshot.first { $0.identifier == candidate.identifier }).usesBuiltInUpdater)
    }
    func testCachedHomebrewResultPreservesResolvedSource() throws {
        let original = bundle(source: .none), cache = CheckResultCache(url: root.appendingPathComponent("results.json"))
        let result = App.Update(app: original, remoteVersion: Version(versionNumber: "2", buildNumber: nil), minimumOSVersion: nil, source: .homebrew, date: nil, releaseNotes: nil, updateAction: .checkOnly)
        cache.record(result, checked: Date()); cache.flush()
        let saved = try XCTUnwrap(cache.preview(for: original))
        XCTAssertEqual(saved.0.source, .homebrew)
        XCTAssertFalse(saved.0.usesBuiltInUpdater)
    }

    func testLateCheckCannotRestoreActionAfterSourceChangesAtSamePathAndVersion() throws {
        let store = AppDataStore(defaults: defaults), original = bundle(source: .sparkle)
        _ = store.set(appBundles: [original])
        let replacement = bundle(source: .appStore)
        _ = store.set(appBundles: [replacement])
        _ = store.set(.success(update(original, action: .builtIn { _ in XCTFail("Stale installer") })), for: original)
        let retained = try XCTUnwrap(store.snapshot.first)
        XCTAssertEqual(retained.bundle.source, .appStore)
        XCTAssertFalse(retained.hasUpdateInformation)
        XCTAssertFalse(retained.usesBuiltInUpdater)
    }

    func testPartialOrEmptyDiscoveryDoesNotForgetNotifiedVersions() {
        let bundle = bundle()
        let app = App(bundle: bundle, update: .success(update(bundle)), isIgnored: false)
        var ledger = UpdateNotificationLedger()
        XCTAssertEqual(ledger.newUpdates(in: [app]).count, 1)
        XCTAssertTrue(ledger.newUpdates(in: []).isEmpty)
        let unverified = App(bundle: bundle, update: nil, isIgnored: false)
        XCTAssertTrue(ledger.newUpdates(in: [unverified]).isEmpty)
        XCTAssertTrue(ledger.newUpdates(in: [app]).isEmpty)
    }

}

private final class ProviderRefreshFixture: @unchecked Sendable {
    let release = DispatchSemaphore(value: 0)
    private let lock = NSLock()
    private var counts: [URL: Int] = [:]
    func record(_ url: URL) -> Int { lock.withLock { counts[url, default: 0] += 1; return counts[url]! } }
    func count(_ url: URL) -> Int { lock.withLock { counts[url, default: 0] } }
}
