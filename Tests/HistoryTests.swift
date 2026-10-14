// Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
import AppKit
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
    private func entry(outcome: HistoryOutcome = .running, date: Date = Date()) -> HistoryEntry {
        HistoryEntry(id: UUID(), date: date, appName: "Fixture", bundleIdentifier: "fr.fixture.app", oldVersion: "1.0", targetVersion: "2.0", provider: "homebrew", outcome: outcome)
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
    func testFinishingActiveRecordEnforcesTerminalRetentionImmediatelyAndOnDisk() async throws {
        let file = root.appendingPathComponent("history.json")
        let store = OperationHistory(file: file, limit: 2)
        let active = entry(date: Date(timeIntervalSince1970: 100)); try store.beginAndWait(active)
        let terminal = [entry(outcome: .failed, date: Date(timeIntervalSince1970: 200)),
                        entry(outcome: .succeeded, date: Date(timeIntervalSince1970: 300))]
        terminal.forEach { store.append($0) }
        let pending = await store.read()
        XCTAssertEqual(pending.count, 3)
        XCTAssertTrue(pending.contains { $0.id == active.id && $0.outcome == .running })

        store.finish(id: active.id, outcome: .succeeded, error: nil)
        let records = await store.read()
        XCTAssertEqual(records.count, 2)
        XCTAssertEqual(Set(records.map(\.id)), Set(terminal.map(\.id)))
        let persisted = try JSONDecoder().decode([HistoryEntry].self, from: Data(contentsOf: file))
        XCTAssertEqual(persisted, records)
        let reopened = await OperationHistory(file: file, limit: 2).read()
        XCTAssertEqual(reopened, records)
    }
    func testHistoryTerminalResultCannotBeOverwritten() async throws {
        let store = OperationHistory(file: root.appendingPathComponent("history.json")), item = entry()
        try store.beginAndWait(item); store.finish(id: item.id, outcome: .failed, error: URLError(.timedOut)); store.finish(id: item.id, outcome: .succeeded, error: nil)
        let records = await store.read(); XCTAssertEqual(records.first?.outcome, .failed); XCTAssertNotNil(records.first?.error)
    }
    func testUnwritableJournalPreventsInstallerExecution() async throws {
        let parent = root.appendingPathComponent("not-a-directory"); try Data().write(to: parent)
        let store = OperationHistory(file: parent.appendingPathComponent("history.json"))
        let queueHistory = OperationHistory(file: parent.appendingPathComponent("other.json"))
        let queue = UpdateQueue(history: queueHistory)
        let journalFinished = expectation(description: "Terminal journal write drained")
        var observedTerminal = false
        let observer = NotificationCenter.default.addObserver(forName: OperationHistory.didChange, object: nil, queue: .main) { note in
            guard note.object as? OperationHistory === queueHistory else { return }
            queueHistory.snapshot { records, _ in
                if !observedTerminal, records.contains(where: { $0.outcome == .failed }) {
                    observedTerminal = true; journalFinished.fulfill()
                }
            }
        }
        defer { NotificationCenter.default.removeObserver(observer) }
        XCTAssertThrowsError(try store.beginAndWait(entry()))
        let op = JournalTestOperation(bundleIdentifier: "fixture", appIdentifier: root.appendingPathComponent("Fixture.app")); op.provider = .homebrew
        let done = expectation(description: "journal failure"); op.completionBlock = { done.fulfill() }
        queue.addOperation(op); await fulfillment(of: [done, journalFinished], timeout: 3)
        XCTAssertFalse(op.executed); XCTAssertNotNil(op.error)
    }
    func testDiagnosticsRedactHomeCredentialsQueriesAndTokens() {
        let result = DiagnosticRedaction.clean(FileManager.default.homeDirectoryForCurrentUser.path + " https://user:password@example.com/feed?token=abcdef secret=hidden")
        for secret in ["password", "abcdef", "hidden", FileManager.default.homeDirectoryForCurrentUser.path] { XCTAssertFalse(result.contains(secret)) }
        XCTAssertFalse(DiagnosticRedaction.clean("Authorization: Bearer private-token").contains("private-token"))
    }
    func testDiagnosticSnapshotSeparatesVerifiedCachedFailedAndDeferredResults() throws {
        let b = try bundle(), defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let now = Date(timeIntervalSince1970: 1_000), checked = Date(timeIntervalSince1970: 900)
        let apps = [
            App(bundle: b, update: .success(update(b, version: "1.0")), isIgnored: false, checkedAt: checked),
            App(bundle: b, update: nil, isIgnored: false),
            App(bundle: b, update: .failure(URLError(.timedOut)), isIgnored: false, checkedAt: checked),
            App(bundle: b, update: .success(update(b, version: "2.0", action: .builtIn { _ in XCTFail("Reporting must not install") })), isIgnored: true, checkedAt: checked, isCachedResult: true),
            App(bundle: b, update: .success(update(b, version: "2.0")), isIgnored: false, checkedAt: checked, snoozedUntil: now.addingTimeInterval(60))
        ]
        let report = DiagnosticReport.capture(apps: apps, history: [], historyError: nil, now: now, defaults: defaults)
        let summary = report.text(includingDetails: false), details = report.text(includingDetails: true)
        for state in ["current", "update-available", "check-failed", "unverified", "cached-unverified"] {
            XCTAssertTrue(summary.contains("\n\(state): 1\n"), state)
            XCTAssertTrue(details.contains("result=\(state);"), state)
        }
        XCTAssertTrue(summary.contains("Flags: ignored=1; snoozed=1"))
        XCTAssertTrue(details.contains("checkedAt=1970-01-01T00:15:00Z; cached=true"))
        XCTAssertTrue(details.contains("checkedAt=never; cached=false"))
        XCTAssertTrue(details.contains("snoozed=true; snoozedUntil=1970-01-01T00:17:40Z"))
        XCTAssertFalse(details.contains("capability=installable"), "A saved result must never regain installation authority in the report")
        XCTAssertTrue(details.contains("capability=checkOnly"))
    }
    func testDiagnosticDefaultSummaryOmitsInventoryAndErrorBodies() throws {
        let b = try bundle(), defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let failure = NSError(domain: "DiagnosticFixture", code: 1, userInfo: [NSLocalizedDescriptionKey: "PRIVATE CURRENT ERROR"])
        let app = App(bundle: b, update: .failure(failure), isIgnored: false)
        var record = entry(outcome: .failed); record.error = "PRIVATE HISTORY ERROR"
        let report = DiagnosticReport.capture(apps: [app], history: [record], historyError: "PRIVATE STORAGE ERROR", defaults: defaults)
        let summary = report.text(includingDetails: false), details = report.text(includingDetails: true)
        for privateDetail in [b.name, b.bundleIdentifier, "PRIVATE CURRENT ERROR", "PRIVATE HISTORY ERROR", "PRIVATE STORAGE ERROR"] {
            XCTAssertFalse(summary.contains(privateDetail), privateDetail)
            XCTAssertTrue(details.contains(privateDetail), privateDetail)
        }
        XCTAssertTrue(summary.contains("check-failed: 1"))
        XCTAssertTrue(summary.contains("History: 1 operations; storage=error"))
        XCTAssertFalse(summary.contains("Recent local operations"))
        XCTAssertFalse(details.contains(b.fileURL.path))
    }
    func testDiagnosticDetailedReportRedactsLegacyFieldsAndPreservesLongBoundedHistory() throws {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let b = App.Bundle(version: Version(versionNumber: "1.0", buildNumber: nil), name: "Fixture secret=name-private", bundleIdentifier: "fr.fixture.report", fileURL: root.appendingPathComponent("Report.app"), source: .sparkle)
        let failure = NSError(domain: "Fixture", code: 1, userInfo: [NSLocalizedDescriptionKey: home + "/Documents https://user:current-password@example.com/feed?token=query-private"])
        let app = App(bundle: b, update: .failure(failure), isIgnored: false)
        var records = (0..<51).map { index in
            HistoryEntry(id: UUID(), date: Date(timeIntervalSince1970: Double(index)), appName: "History fixture \(index)", bundleIdentifier: "fr.fixture.history", oldVersion: "1.0", targetVersion: "2.0", provider: "sparkle", outcome: .failed, error: String(repeating: "Readable diagnostic context. ", count: 5) + "token=history-private")
        }
        records[49].error = "LAST INCLUDED HISTORY ERROR\nAuthorization: Bearer header-private"
        records[50].error = "EXCLUDED HISTORY ERROR"
        let report = DiagnosticReport.capture(apps: [app], history: records, historyError: "STORAGE END MARKER secret=storage-private", defaults: defaults).text(includingDetails: true)
        XCTAssertGreaterThan(report.count, 4096)
        for secret in [home, "name-private", "current-password", "query-private", "history-private", "header-private", "storage-private"] { XCTAssertFalse(report.contains(secret), secret) }
        XCTAssertTrue(report.contains("LAST INCLUDED HISTORY ERROR"))
        XCTAssertFalse(report.contains("EXCLUDED HISTORY ERROR"))
        XCTAssertFalse(report.contains("History fixture 50"))
        XCTAssertTrue(report.contains("STORAGE END MARKER"), "Cleaning must not truncate the entire report at one field's size bound")
    }
    @MainActor func testDiagnosticPreviewCopiesAndSavesOnlyTheDisplayedSnapshot() throws {
        let b = try bundle(), defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let report = DiagnosticReport.capture(apps: [App(bundle: b, update: nil, isIgnored: false)], history: [entry()], historyError: nil, defaults: defaults)
        let pasteboard = NSPasteboard(name: .init("fr.squamifer.Update.diagnostic-test." + UUID().uuidString))
        defer { pasteboard.releaseGlobally() }
        pasteboard.clearContents(); pasteboard.setString("untouched clipboard", forType: .string)
        let controller = DiagnosticPreviewController(report: report, pasteboard: pasteboard)
        func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
        let views = descendants(controller.view)
        let text = try XCTUnwrap(views.first { $0.identifier?.rawValue == "diagnostic.text" } as? NSTextView)
        let details = try XCTUnwrap(views.first { $0.identifier?.rawValue == "diagnostic.includeDetails" } as? NSButton)
        let copy = try XCTUnwrap(views.first { $0.identifier?.rawValue == "diagnostic.copy" } as? NSButton)
        XCTAssertEqual(pasteboard.string(forType: .string), "untouched clipboard")
        XCTAssertEqual(details.state, .off)
        XCTAssertEqual(text.string, report.text(includingDetails: false))
        XCTAssertFalse(text.isEditable); XCTAssertTrue(text.isSelectable)
        XCTAssertTrue(text.enclosingScrollView?.hasVerticalScroller == true)
        copy.performClick(nil)
        XCTAssertEqual(pasteboard.string(forType: .string), text.string)
        details.performClick(nil)
        XCTAssertEqual(text.string, report.text(includingDetails: true))
        XCTAssertEqual(pasteboard.string(forType: .string), report.text(includingDetails: false), "Including details must not implicitly change the clipboard")
        copy.performClick(nil)
        XCTAssertEqual(pasteboard.string(forType: .string), text.string)
        let destination = root.appendingPathComponent("diagnostic.txt")
        try DiagnosticReport.write(text.string, to: destination)
        XCTAssertEqual(try String(contentsOf: destination, encoding: .utf8), text.string)
        details.performClick(nil)
        XCTAssertEqual(text.string, report.text(includingDetails: false))
        XCTAssertEqual(try String(contentsOf: destination, encoding: .utf8), report.text(includingDetails: true), "A later preview change must leave the explicit saved snapshot intact")
    }
    func testHistorySearchCombinesAccentsWordsAndAttentionScope() {
        let photo = HistoryEntry(id: UUID(), date: Date(), appName: "Éditeur Photo", bundleIdentifier: "fr.fixture.photo", oldVersion: "1.0", targetVersion: "2.0", provider: "sparkle", outcome: .failed)
        var interrupted = photo; interrupted.outcome = .interrupted
        var cancelled = photo; cancelled.outcome = .cancelled
        var external = photo; external.outcome = .externalRequested
        let entries = [photo, interrupted, cancelled, external]
        XCTAssertEqual(HistoryPresentation.filter(entries, query: "  EDITEUR   sparkle ", issuesOnly: false).count, 4)
        XCTAssertEqual(HistoryPresentation.filter(entries, query: "photo 2.0", issuesOnly: true).map(\.outcome), [.failed, .interrupted])
        XCTAssertEqual(HistoryPresentation.filter(entries, query: "fr.fixture", issuesOnly: false).count, 4)
        XCTAssertTrue(HistoryPresentation.filter(entries, query: "other", issuesOnly: true).isEmpty)
        XCTAssertEqual(HistoryPresentation.filter(entries, query: "  \n ", issuesOnly: true).count, 2)
    }
    func testHistoryDetailsRedactLegacyErrorsAndKeepTheirEndingReadable() {
        var item = entry(outcome: .failed)
        item.finishedAt = Date()
        item.error = FileManager.default.homeDirectoryForCurrentUser.path + "/Library/Fixture "
            + "https://user:private-pass@example.com/download?token=private-token\n"
            + String(repeating: "A diagnostic line to inspect.\n", count: 80) + "END OF ERROR"
        let text = HistoryPresentation.details(for: item)
        XCTAssertTrue(text.contains("END OF ERROR"))
        XCTAssertTrue(text.contains("1.0 → 2.0"))
        for secret in [FileManager.default.homeDirectoryForCurrentUser.path, "private-pass", "private-token"] { XCTAssertFalse(text.contains(secret)) }
    }
    @MainActor func testHistorySelectionSurvivesRefreshAndClearsWhenFilteredOrDeselected() throws {
        let controller = HistoryViewController(history: nil)
        let selected = entry(outcome: .failed)
        controller.display(records: [selected], error: "History storage warning")
        func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
        let views = descendants(controller.view)
        let table = try XCTUnwrap(views.first { $0.identifier?.rawValue == "history.table" } as? NSTableView)
        let details = try XCTUnwrap(views.first { $0.identifier?.rawValue == "history.details" } as? NSTextView)
        let search = try XCTUnwrap(views.first { $0.identifier?.rawValue == "history.search" } as? NSSearchField)
        let warning = try XCTUnwrap(views.first { $0.identifier?.rawValue == "history.warning" } as? NSTextField)
        table.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
        XCTAssertEqual(details.string, HistoryPresentation.details(for: selected))
        details.setSelectedRange(NSRange(location: 0, length: 7))
        controller.display(records: [entry(), selected], error: "History storage warning")
        XCTAssertEqual(table.selectedRow, 1)
        XCTAssertEqual(details.selectedRange(), NSRange(location: 0, length: 7))
        var changed = selected; changed.outcome = .succeeded
        controller.display(records: [entry(), changed], error: "History storage warning")
        XCTAssertEqual(table.selectedRow, 1)
        XCTAssertEqual(details.string, HistoryPresentation.details(for: changed))
        XCTAssertEqual(warning.stringValue, "History storage warning")
        search.stringValue = "unmatched application"
        controller.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification, object: search))
        XCTAssertEqual(table.numberOfRows, 0); XCTAssertEqual(table.selectedRow, -1)
        let placeholder = NSLocalizedString("HistorySelectOperation", comment: "")
        XCTAssertEqual(details.string, placeholder)
        search.stringValue = ""
        controller.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification, object: search))
        table.selectRowIndexes(IndexSet(integer: 1), byExtendingSelection: false)
        table.deselectAll(nil)
        XCTAssertEqual(details.string, placeholder)
        XCTAssertFalse(details.isEditable); XCTAssertTrue(details.isSelectable)
        XCTAssertTrue(details.enclosingScrollView?.hasVerticalScroller == true)
    }
    @MainActor func testHistoryColumnsFitTheMinimumWindowWidth() throws {
        let controller = HistoryViewController(history: nil)
        let window = NSWindow(contentViewController: controller)
        window.setContentSize(NSSize(width: 700, height: 440))
        controller.display(records: [entry(outcome: .failed)])
        window.contentView?.layoutSubtreeIfNeeded()
        func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
        let table = try XCTUnwrap(descendants(controller.view).first { $0.identifier?.rawValue == "history.table" } as? NSTableView)
        let clip = try XCTUnwrap(table.enclosingScrollView?.contentView)
        XCTAssertGreaterThan(clip.bounds.width, 500)
        XCTAssertLessThanOrEqual(table.frame.width, clip.bounds.width + 1)
        XCTAssertGreaterThanOrEqual(table.rect(ofColumn: 0).minX, 0)
        XCTAssertLessThanOrEqual(table.rect(ofColumn: table.numberOfColumns - 1).maxX, clip.bounds.width + 1)
        XCTAssertFalse(controller.view.needsLayout)
        window.setContentSize(NSSize(width: 820, height: 520))
        window.contentView?.layoutSubtreeIfNeeded()
        XCTAssertLessThanOrEqual(table.rect(ofColumn: table.numberOfColumns - 1).maxX, clip.bounds.width + 1)
        XCTAssertFalse(controller.view.needsLayout)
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
