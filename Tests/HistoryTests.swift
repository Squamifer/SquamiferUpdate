// Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
import XCTest
@testable import SquamiferUpdate

final class HistoryTests: XCTestCase {
    private var root: URL!
    private var suite: String!
    override func setUpWithError() throws {
        suite = "fr.squamifer.Update.fixture." + UUID().uuidString
        root = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }
    override func tearDownWithError() throws {
        UserDefaults.standard.removePersistentDomain(forName: suite)
        try FileManager.default.removeItem(at: root)
    }
    private func entry(outcome: HistoryOutcome = .running) -> HistoryEntry {
        HistoryEntry(id: UUID(), date: Date(), appName: "Fixture", bundleIdentifier: "fr.fixture.app", oldVersion: "1.0", targetVersion: "2.0", provider: "homebrew", outcome: outcome)
    }
    private func bundle() throws -> App.Bundle {
        let app = root.appendingPathComponent("Fixture.app")
        try FileManager.default.createDirectory(at: app.appendingPathComponent("Contents"), withIntermediateDirectories: true)
        let info = ["CFBundlePackageType": "APPL", "CFBundleName": "Fixture", "CFBundleIdentifier": "fr.fixture.app", "CFBundleShortVersionString": "1.0", "CFBundleVersion": "10"]
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0).write(to: app.appendingPathComponent("Contents/Info.plist"))
        return try XCTUnwrap(BundleCollector.bundle(forAppAt: app))
    }
    private func update(_ bundle: App.Bundle, version: String, action: App.Update.Action = .checkOnly) -> App.Update {
        App.Update(app: bundle, remoteVersion: Version(versionNumber: version, buildNumber: nil), minimumOSVersion: nil, source: .homebrew, date: nil, releaseNotes: nil, updateAction: action)
    }
    func testHistoryPersistsOutcomeVersionsAndDate() async throws {
        let file = root.appendingPathComponent("history.json"), item = entry()
        let store = OperationHistory(file: file)
        try store.beginAndWait(item)
        store.finish(id: item.id, outcome: .succeeded, error: nil)
        let records = await store.read(); XCTAssertEqual(records.count, 1); XCTAssertEqual(records.first?.outcome, .succeeded)
        let reopened = await OperationHistory(file: file).read()
        XCTAssertEqual(reopened, records); XCTAssertEqual(reopened.first?.oldVersion, "1.0"); XCTAssertNotNil(reopened.first?.finishedAt)
        XCTAssertEqual((try FileManager.default.attributesOfItem(atPath: file.path)[.posixPermissions] as? NSNumber)?.intValue, 0o600)
    }
    func testUnfinishedHistoryBecomesInterruptedOnReload() async throws {
        let file = root.appendingPathComponent("history.json"), store = OperationHistory(file: root.appendingPathComponent("history.json"))
        try store.beginAndWait(entry())
        let reopened = await OperationHistory(file: file).read(); XCTAssertEqual(reopened.first?.outcome, .interrupted)
    }
    func testHistoryPreservesCorruptOriginal() async throws {
        let file = root.appendingPathComponent("history.json"), bad = Data("corrupt original".utf8)
        try bad.write(to: file)
        let records = await OperationHistory(file: file).read(); XCTAssertTrue(records.isEmpty)
        let saved = try XCTUnwrap(FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil).first { $0.lastPathComponent.hasPrefix("history-unreadable-") })
        XCTAssertEqual(try Data(contentsOf: saved), bad)
    }
    func testHistoryRetentionIsBoundedAndPreservesActiveRecords() async throws {
        let store = OperationHistory(file: root.appendingPathComponent("history.json"), limit: 2)
        let active = entry(); try store.beginAndWait(active)
        for _ in 0..<5 { store.append(entry(outcome: .failed)) }
        let records = await store.read(); XCTAssertEqual(records.count, 3); XCTAssertTrue(records.contains { $0.id == active.id })
    }
    func testHistoryTerminalResultCannotBeOverwritten() async throws {
        let store = OperationHistory(file: root.appendingPathComponent("history.json")), item = entry()
        try store.beginAndWait(item); store.finish(id: item.id, outcome: .failed, error: URLError(.timedOut)); store.finish(id: item.id, outcome: .succeeded, error: nil)
        let records = await store.read(); XCTAssertEqual(records.first?.outcome, .failed); XCTAssertNotNil(records.first?.error)
    }
    func testUnwritableJournalPreventsInstallerExecution() throws {
        let parent = root.appendingPathComponent("not-a-directory"); try Data().write(to: parent)
        let store = OperationHistory(file: parent.appendingPathComponent("history.json")), queue = UpdateQueue(history: OperationHistory(file: parent.appendingPathComponent("other.json")))
        XCTAssertThrowsError(try store.beginAndWait(entry()))
        let op = JournalTestOperation(bundleIdentifier: "fixture", appIdentifier: root.appendingPathComponent("Fixture.app")); op.provider = .homebrew
        let done = expectation(description: "journal failure"); op.completionBlock = { done.fulfill() }
        queue.addOperation(op); wait(for: [done], timeout: 3)
        XCTAssertFalse(op.executed); XCTAssertNotNil(op.error)
    }
    func testDiagnosticsRedactHomeCredentialsQueriesAndTokens() {
        let result = DiagnosticRedaction.clean(FileManager.default.homeDirectoryForCurrentUser.path + " https://user:password@example.com/feed?token=abcdef secret=hidden")
        for secret in ["password", "abcdef", "hidden", FileManager.default.homeDirectoryForCurrentUser.path] { XCTAssertFalse(result.contains(secret)) }
        XCTAssertFalse(DiagnosticRedaction.clean("Authorization: Bearer private-token").contains("private-token"))
    }
    func testSnapshotScopeAndBounds() throws {
        let b = try bundle(), current = App(bundle: b, update: .success(update(b, version: "1.0")), isIgnored: false)
        let pending = App(bundle: b, update: nil, isIgnored: false), ignored = current.with(ignoredState: true)
        let all = AppListSnapshot(withApps: [current, pending, ignored], filterQuery: nil, scope: .allApps)
        XCTAssertEqual(all.entries.compactMap { if case .app(let app) = $0 { app } else { nil } }.count, 3)
        XCTAssertTrue(AppListSnapshot(withApps: [current, pending], filterQuery: nil, scope: .updates).entries.isEmpty)
        let onlyIgnored = AppListSnapshot(withApps: [current, ignored], filterQuery: nil, scope: .ignored)
        XCTAssertEqual(onlyIgnored.entries.compactMap { if case .app(let app) = $0 { app } else { nil } }.count, 1)
        XCTAssertNil(all.app(at: -1)); XCTAssertNil(all.app(at: 999)); XCTAssertFalse(all.isSectionHeader(at: 999))
    }
    func testIgnoredVersionPersistsAndNewVersionReappears() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite)), b = try bundle(), store = AppDataStore(defaults: defaults)
        _ = store.set(appBundles: [b]); let v2 = store.set(.success(update(b, version: "2.0")), for: b); store.ignoreVersion(for: v2)
        let reopened = AppDataStore(defaults: defaults); _ = reopened.set(appBundles: [b])
        XCTAssertTrue(reopened.set(.success(update(b, version: "2.0")), for: b).isIgnored)
        XCTAssertFalse(reopened.set(.success(update(b, version: "3.0")), for: b).isIgnored)
    }
    func testWholeAppIgnoreSurvivesNewVersionAndCanBeCleared() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite)), b = try bundle(), store = AppDataStore(defaults: defaults)
        _ = store.set(appBundles: [b]); let app = store.set(.success(update(b, version: "2.0")), for: b); store.setIgnoredState(true, for: app)
        let next = store.set(.success(update(b, version: "3.0")), for: b); XCTAssertTrue(next.isIgnored)
        store.setIgnoredState(false, for: next); XCTAssertFalse(store.set(.success(update(b, version: "3.0")), for: b).isIgnored)
    }
    func testSummaryNeverCountsUnknownOrFailedChecksAsCurrent() throws {
        let b = try bundle()
        let unknown = App(bundle: b, update: nil, isIgnored: false)
        let failed = App(bundle: b, update: .failure(URLError(.timedOut)), isIgnored: false)
        let current = App(bundle: b, update: .success(update(b, version: "1.0")), isIgnored: false)
        let summary = AppSummary([unknown, failed, current]); XCTAssertEqual(summary.current, 1); XCTAssertEqual(summary.errors, 1); XCTAssertEqual(summary.unknown, 1)
        XCTAssertEqual(AppSummary([current], operationFailures: [current.identifier]).errors, 1)
    }
    func testSummarySeparatesInstallationExternalAndCheckOnly() throws {
        let b = try bundle()
        let apps = [App.Update.Action.builtIn(block: { _ in }), .external(label: "External", block: { _ in }), .checkOnly].map { App(bundle: b, update: .success(update(b, version: "2.0", action: $0)), isIgnored: false) }
        let summary = AppSummary(apps); XCTAssertEqual(summary.updates, 3); XCTAssertEqual(summary.installable, 1); XCTAssertEqual(summary.external, 1); XCTAssertEqual(summary.checkOnly, 1)
    }
}

private final class JournalTestOperation: UpdateOperation, @unchecked Sendable {
    var executed = false
    override func execute() { executed = true; finish() }
}
