// Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
import AppIntents
import os
import XCTest
@testable import SquamiferUpdate

@MainActor final class IntentTests: XCTestCase {
    private func app(_ name: String, remote: String = "2.0", ignored: Bool = false, cached: Bool = false, checkedAt: Date? = Date()) -> App {
        let bundle = App.Bundle(version: Version(versionNumber: "1.0", buildNumber: nil), name: name, bundleIdentifier: "fr.squamifer.intent." + name, fileURL: URL(fileURLWithPath: "/nonexistent/\(name).app"), source: .sparkle)
        let update = App.Update(app: bundle, remoteVersion: Version(versionNumber: remote, buildNumber: nil), minimumOSVersion: nil, source: .sparkle, date: nil, releaseNotes: nil, updateAction: .checkOnly)
        return App(bundle: bundle, update: .success(update), isIgnored: ignored, checkedAt: checkedAt, isCachedResult: cached)
    }
    func testSummaryListsOnlyUpdatesTheApplicationWouldShow() {
        let summary = IntentSummary([app("Zebra"), app("alpha"), app("Current", remote: "1.0"), app("Ignored", ignored: true), app("Cached", cached: true)], complete: true)
        XCTAssertEqual(summary.names, ["alpha", "Zebra"])
        XCTAssertTrue(summary.text.contains("2")); XCTAssertTrue(summary.text.hasSuffix("alpha, Zebra"))
    }
    func testUnfinishedCheckNeverClaimsThatNothingIsAvailable() {
        let none = NSLocalizedString("IntentNoUpdate", comment: ""), unfinished = NSLocalizedString("IntentIncomplete", comment: "")
        XCTAssertEqual(IntentSummary([app("Current", remote: "1.0")], complete: true).text, none)
        XCTAssertEqual(IntentSummary([app("Current", remote: "1.0")], complete: false).text, unfinished)
        let partial = IntentSummary([app("Alpha")], complete: false).text; XCTAssertTrue(partial.contains("Alpha")); XCTAssertTrue(partial.hasSuffix(unfinished))
    }
    func testCompletionNeedsARecentAnswerForEveryApplication() {
        let start = Date()
        XCTAssertFalse(UpdateCheckCoordinator.isComplete([], since: start), "Nothing found yet is not an answer")
        XCTAssertTrue(UpdateCheckCoordinator.isComplete([app("A"), app("B")], since: start))
        XCTAssertFalse(UpdateCheckCoordinator.isComplete([app("A"), app("B", checkedAt: nil)], since: start))
        XCTAssertFalse(UpdateCheckCoordinator.isComplete([app("A", checkedAt: start.addingTimeInterval(-1))], since: start))
        XCTAssertFalse(UpdateCheckCoordinator.isComplete([app("A", cached: true)], since: start))
    }
    func testCheckReturnsPromptlyOrGivesUp() async {
        let suite = "fr.squamifer.intent." + UUID().uuidString, defaults = UserDefaults(suiteName: suite)!; defer { defaults.removePersistentDomain(forName: suite) }
        let store = AppDataStore(defaults: defaults), coordinator = UpdateCheckCoordinator(dataStore: store) { _, _, _ in nil }
        let bundle = app("Recent").bundle; _ = store.set(appBundles: [bundle])
        _ = store.set(.failure(UpdateError.updateInfoUnavailable), for: bundle)
        let recent = await coordinator.checkAll(timeout: 0); XCTAssertTrue(recent, "A failed check is an answer too")
    }
    /// A shortcut asks for a check while the launch is still listing the applications.
    func testCheckRequestedBeforeTheFirstScanKeepsEveryAnswer() async throws {
        let suite = "fr.squamifer.intent." + UUID().uuidString, defaults = UserDefaults(suiteName: suite)!; defer { defaults.removePersistentDomain(forName: suite) }
        let store = AppDataStore(defaults: defaults), bundle = app("Early").bundle, checks = OSAllocatedUnfairLock(initialState: 0)
        let coordinator = UpdateCheckCoordinator(dataStore: store) { _, _, completion in
            BlockOperation { checks.withLock { $0 += 1 }; completion(.failure(UpdateError.updateInfoUnavailable)) }
        }
        let early = expectation(forNotification: UpdateCheckCoordinator.didFinish, object: coordinator)
        coordinator.runUpdateCheck(on: [bundle]); await fulfillment(of: [early], timeout: 3)
        XCTAssertEqual(checks.withLock { $0 }, 0, "Its answer could not be stored")
        let listed = expectation(forNotification: UpdateCheckCoordinator.didFinish, object: coordinator)
        coordinator.runUpdateCheck(on: store.set(appBundles: [bundle]).map(\.bundle)); await fulfillment(of: [listed], timeout: 3)
        XCTAssertEqual(checks.withLock { $0 }, 1); XCTAssertNotNil(store.snapshot.first?.checkedAt)
    }
    func testShortcutsAreDeclaredAndTranslated() throws {
        XCTAssertEqual(UpdateShortcuts.appShortcuts.count, 2)
        XCTAssertEqual(CheckForUpdatesIntent.supportedModes, .background)
        XCTAssertTrue(FileManager.default.fileExists(atPath: Bundle.main.bundleURL.appendingPathComponent("Contents/Resources/Metadata.appintents/extract.actionsdata").path))
        for language in ["fr", "en"] {
            let folder = try XCTUnwrap(Bundle.main.url(forResource: language, withExtension: "lproj"))
            for (file, count) in [("AppShortcuts", 3), ("Localizable", 7)] {
                let strings = try XCTUnwrap(NSDictionary(contentsOf: folder.appendingPathComponent(file + ".strings")) as? [String: String])
                XCTAssertEqual(strings.keys.filter { file == "AppShortcuts" || $0.hasPrefix("Intent") }.count, count, "\(language) \(file)")
                if file == "AppShortcuts" { XCTAssertTrue(strings.allSatisfy { $0.key.contains("${applicationName}") && $0.value.contains("${applicationName}") }) }
            }
        }
    }
}
