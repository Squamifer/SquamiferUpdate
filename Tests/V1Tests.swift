// Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
import AppKit
import XCTest
@testable import SquamiferUpdate

final class V1Tests: XCTestCase {
    private func entry(identifier: String = "fr.fixture.app") throws -> AppStoreEntry {
        let data = try JSONSerialization.data(withJSONObject: ["results": [["bundleId": identifier,
            "version": "2.0", "trackViewUrl": "https://apps.apple.com/app/id12345", "trackId": 12345,
            "minimumOsVersion": "27.0"]]])
        return try AppStoreUpdateCheckerOperation.parse(data, expectedBundleIdentifier: identifier)
    }
    private func fixture(bundle: App.Bundle? = nil, remote: String = "2.0", notes: String = "New", source: App.Source = .homebrew) -> App {
        let bundle = bundle ?? App.Bundle(version: Version(versionNumber: "1.0", buildNumber: nil), name: "Store Fixture", bundleIdentifier: "fr.fixture.app", fileURL: URL(fileURLWithPath: "/tmp/SquamiferStoreFixture.app"), source: source)
        let update = App.Update(app: bundle, remoteVersion: Version(versionNumber: remote, buildNumber: nil), minimumOSVersion: nil, source: source, date: nil, releaseNotes: .html(string: notes), updateAction: .checkOnly)
        return App(bundle: bundle, update: .success(update), isIgnored: false)
    }
    func testStoreAlternativeOnlyForOutdatedCatalogApps() {
        XCTAssertTrue(AppStoreAlternativeResolver.isEligible(fixture()))
        XCTAssertFalse(AppStoreAlternativeResolver.isEligible(fixture(remote: "1.0")))
        XCTAssertFalse(AppStoreAlternativeResolver.isEligible(fixture(source: .appStore)))
        XCTAssertFalse(AppStoreAlternativeResolver.isEligible(fixture(source: .sparkle)))
    }
    func testInstalledHomebrewDoesNotTriggerStoreLookup() async {
        let resolver = AppStoreAlternativeResolver(homebrewAvailable: { true }, lookup: { _, _ in XCTFail("Unnecessary network lookup"); return nil })
        let result = await resolver.resolve(bundleIdentifier: "fr.fixture.app")
        XCTAssertNil(result)
    }
    func testStoreRequestsAreSharedAndCached() async throws {
        let expected = try entry()
        let calls = LookupCalls()
        let resolver = AppStoreAlternativeResolver(homebrewAvailable: { false }, lookup: { identifier, country in
            await calls.record(); XCTAssertEqual(identifier, expected.bundleIdentifier); XCTAssertEqual(country, "FR")
            try await Task.sleep(for: .milliseconds(30))
            return expected
        })
        async let first = resolver.resolve(bundleIdentifier: "fr.fixture.app", country: "fr")
        async let second = resolver.resolve(bundleIdentifier: "fr.fixture.app", country: "FR")
        let (one, two) = await (first, second)
        let three = await resolver.resolve(bundleIdentifier: "fr.fixture.app", country: "FR")
        XCTAssertEqual(one?.pageURL, expected.pageURL); XCTAssertEqual(two?.pageURL, expected.pageURL); XCTAssertEqual(three?.pageURL, expected.pageURL)
        let count = await calls.count; XCTAssertEqual(count, 1)
    }
    func testMissingStoreEditionIsCached() async {
        let calls = LookupCalls()
        let resolver = AppStoreAlternativeResolver(homebrewAvailable: { false }, lookup: { _, _ in await calls.record(); return nil })
        let one = await resolver.resolve(bundleIdentifier: "fr.fixture.app")
        let two = await resolver.resolve(bundleIdentifier: "fr.fixture.app")
        XCTAssertNil(one); XCTAssertNil(two)
        let count = await calls.count; XCTAssertEqual(count, 1)
    }
    func testWrongStoreIdentityNeverEscapesSharedRequest() async throws {
        let wrong = try entry(identifier: "other.publisher")
        let resolver = AppStoreAlternativeResolver(homebrewAvailable: { false }, lookup: { _, _ in
            try await Task.sleep(for: .milliseconds(30)); return wrong
        })
        async let first = resolver.resolve(bundleIdentifier: "fr.fixture.app")
        async let second = resolver.resolve(bundleIdentifier: "fr.fixture.app")
        let (one, two) = await (first, second)
        XCTAssertNil(one); XCTAssertNil(two)
    }
    func testStoreNetworkFailureDoesNotProduceAnAction() async {
        let resolver = AppStoreAlternativeResolver(homebrewAvailable: { false }, lookup: { _, _ in throw URLError(.notConnectedToInternet) })
        let result = await resolver.resolve(bundleIdentifier: "fr.fixture.app")
        XCTAssertNil(result)
    }
    @MainActor func testNewScanReplacesNotesForUnchangedInstalledVersion() {
        let provider = ReleaseNotesProvider()
        let first = fixture(notes: "Old release")
        let second = fixture(bundle: first.bundle, remote: "3.0", notes: "New release")
        XCTAssertEqual(first, second, "Installed identity intentionally remains the same")
        var text: String?
        provider.releaseNotes(for: first) { text = try? $0.get().string }
        XCTAssertEqual(text, "Old release")
        provider.releaseNotes(for: second) { text = try? $0.get().string }
        XCTAssertEqual(text, "New release")
    }
    @MainActor func testStoreAlternativeAppearsThenClearsOnSelectionChange() async throws {
        let expected = try entry()
        let completed = expectation(description: "Store lookup completed")
        let resolver = AppStoreAlternativeResolver(homebrewAvailable: { false }, lookup: { _, _ in completed.fulfill(); return expected })
        let controller = ReleaseNotesViewController(storeResolver: resolver)
        controller.display(releaseNotesFor: fixture())
        await fulfillment(of: [completed], timeout: 2)
        let button = try XCTUnwrap(descendants(controller.view).first { $0.identifier?.rawValue == "detail.storeAlternative" } as? NSButton)
        // Wait for the asynchronous result's main-actor presentation, without opening an external app.
        for _ in 0..<100 where button.isHiddenOrHasHiddenAncestor { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertFalse(button.isHiddenOrHasHiddenAncestor)
        controller.display(releaseNotesFor: fixture(remote: "1.0"))
        XCTAssertTrue(button.isHiddenOrHasHiddenAncestor)
        controller.display(releaseNotesFor: nil)
    }
    func testListMotionHonorsPreferenceAccessibilityAndEnergyMode() {
        XCTAssertTrue(ListMotionPreference.allowsTransition(enabled: true, reduceMotion: false, lowPower: false))
        XCTAssertFalse(ListMotionPreference.allowsTransition(enabled: false, reduceMotion: false, lowPower: false))
        XCTAssertFalse(ListMotionPreference.allowsTransition(enabled: true, reduceMotion: true, lowPower: false))
        XCTAssertFalse(ListMotionPreference.allowsTransition(enabled: true, reduceMotion: false, lowPower: true))
    }
    @MainActor private func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
}

private actor LookupCalls {
    private(set) var count = 0
    func record() { count += 1 }
}
