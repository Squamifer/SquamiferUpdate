// Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
import AppKit
import Sparkle
import XCTest
@testable import SquamiferUpdate

@MainActor final class CriticalUpdateTests: XCTestCase {
    private func app(_ name: String = "Critical Fixture", critical: Bool = true, remote: String = "2.0", cached: Bool = false, snoozedUntil: Date? = nil) -> App {
        let bundle = App.Bundle(version: Version(versionNumber: "1.0", buildNumber: nil), name: name, bundleIdentifier: "fr.squamifer.critical", fileURL: FileManager.default.temporaryDirectory.appendingPathComponent(name + ".app"), source: .sparkle)
        let update = App.Update(app: bundle, remoteVersion: Version(versionNumber: remote, buildNumber: nil), minimumOSVersion: nil, source: .sparkle, date: nil, releaseNotes: nil, updateAction: .checkOnly, isCritical: critical)
        return App(bundle: bundle, update: .success(update), isIgnored: false, checkedAt: Date(), isCachedResult: cached, snoozedUntil: snoozedUntil)
    }
    private func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
    private let critical = NSLocalizedString("CriticalUpdateStatus", comment: "")

    /// Reads real feeds through the same end of check as the application.
    private func checked(_ extra: [String: Any]) async throws -> App.Update {
        let bundle = App.Bundle(version: Version(versionNumber: "1.0", buildNumber: "1"), name: "Feed", bundleIdentifier: "fr.squamifer.feed", fileURL: FileManager.default.temporaryDirectory.appendingPathComponent("Feed-\(UUID().uuidString).app"), source: .sparkle)
        let done = expectation(description: "checked"); nonisolated(unsafe) var result: Result<App.Update, Error>?
        let operation = SparkleUpdateCheckerOperation(with: bundle, repository: nil) { result = $0; done.fulfill() }
        let item = try XCTUnwrap(SUAppcastItem(dictionary: extra.merging(["title": "2.0", "enclosure": ["url": "https://example.com/Feed.zip", "sparkle:version": "2", "sparkle:shortVersionString": "2.0", "length": "10"]]) { $1 }))
        operation.showUpdateNotFoundWithError(NSError(domain: SUSparkleErrorDomain, code: Int(SUError.noUpdateError.rawValue), userInfo: [SPULatestAppcastItemFoundKey: item])) {}
        await fulfillment(of: [done], timeout: 10); return try XCTUnwrap(result).get()
    }
    func testOnlyThePublisherDecides() async throws {
        let marked = try await checked(["sparkle:tags": ["sparkle:criticalUpdate"]]); XCTAssertTrue(marked.isCritical)
        let ordinary = try await checked([:]); XCTAssertFalse(ordinary.isCritical)
    }
    func testFlagSurvivesSanitizationButNotInstallation() {
        XCTAssertTrue(app().isCriticalUpdate); XCTAssertFalse(app(critical: false).isCriticalUpdate)
        XCTAssertFalse(app(remote: "1.0").isCriticalUpdate, "An installed critical update no longer needs attention")
    }
    func testDetailNamesTheCriticalUpdate() throws {
        let detail = ReleaseNotesViewController(); let views = descendants(detail.view)
        let status = try XCTUnwrap(views.first { $0.identifier?.rawValue == "detail.status" } as? NSTextField)
        detail.display(releaseNotesFor: app()); XCTAssertEqual(status.stringValue, critical); XCTAssertEqual(status.textColor, .systemRed)
        detail.display(releaseNotesFor: app(critical: false)); XCTAssertEqual(status.stringValue, NSLocalizedString("AvailableStatus", comment: "")); XCTAssertEqual(status.textColor, .labelColor)
        detail.display(releaseNotesFor: app(cached: true)); XCTAssertNotEqual(status.stringValue, critical); XCTAssertEqual(status.textColor, .labelColor)
        detail.display(releaseNotesFor: app(snoozedUntil: Date().addingTimeInterval(3_600))); XCTAssertNotEqual(status.stringValue, critical); XCTAssertEqual(status.textColor, .labelColor)
    }
    func testListRowIsDescribedForAccessibilityToo() throws {
        let cell = UpdateCell(frame: NSRect(x: 0, y: 0, width: 320, height: 56))
        let symbol = try XCTUnwrap(descendants(cell).compactMap { $0 as? NSImageView }.last)
        cell.app = app(); XCTAssertEqual(symbol.toolTip, critical); XCTAssertEqual(symbol.accessibilityLabel(), critical); XCTAssertEqual(symbol.contentTintColor, .systemRed); XCTAssertNotNil(symbol.image)
        cell.app = app(critical: false); XCTAssertNotEqual(symbol.toolTip, critical); XCTAssertEqual(symbol.contentTintColor, .secondaryLabelColor)
    }
    func testNotificationNamesCriticalUpdatesSeparately() {
        let mixed = BackgroundActivityController.notification(for: [app("Alpha", critical: false), app("Bravo")])
        XCTAssertEqual(mixed.subtitle, String(format: NSLocalizedString("NotificationCriticalFormat", comment: ""), "Bravo")); XCTAssertEqual(mixed.body, "Alpha, Bravo")
        XCTAssertEqual(BackgroundActivityController.notification(for: [app(critical: false)]).subtitle, "")
    }
}
