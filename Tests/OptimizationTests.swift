// Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
import AppKit
import Sparkle
import XCTest
@testable import SquamiferUpdate

/// The selected application stays readable while checks complete around it.
@MainActor final class DetailRefreshTests: XCTestCase {
    private let bundle = App.Bundle(version: Version(versionNumber: "1.0", buildNumber: nil), name: "Refresh Fixture", bundleIdentifier: "fr.squamifer.refresh", fileURL: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".app"), source: .sparkle)
    private let longNotes = (1...300).map { "<p>Paragraph \($0)</p>" }.joined()
    private func app(remote: String = "2.0", notes: App.Update.ReleaseNotes?, checkedAt: Date = Date()) -> App {
        let update = App.Update(app: bundle, remoteVersion: Version(versionNumber: remote, buildNumber: nil), minimumOSVersion: nil, source: .sparkle, date: nil, releaseNotes: notes, updateAction: .checkOnly)
        return App(bundle: bundle, update: .success(update), isIgnored: false, checkedAt: checkedAt)
    }
    private func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
    private func show(_ controller: ReleaseNotesViewController) throws -> (window: NSWindow, notes: NSTextView, scroll: NSScrollView) {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 660), styleMask: [.titled], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false; window.contentViewController = controller
        let notes = try XCTUnwrap(descendants(controller.view).compactMap { $0 as? NSTextView }.first)
        return (window, notes, try XCTUnwrap(notes.enclosingScrollView))
    }

    func testRepeatedCheckKeepsReadingPosition() throws {
        let controller = ReleaseNotesViewController(); let (window, notes, scroll) = try show(controller)
        controller.display(releaseNotesFor: app(notes: .html(string: longNotes), checkedAt: Date(timeIntervalSince1970: 0)))
        window.layoutIfNeeded(); controller.view.layoutSubtreeIfNeeded()
        scroll.contentView.scroll(to: NSPoint(x: 0, y: 900))
        let freshness = try XCTUnwrap(descendants(controller.view).first { $0.identifier?.rawValue == "detail.freshness" } as? NSTextField)
        let before = freshness.stringValue
        controller.display(releaseNotesFor: app(notes: .html(string: longNotes), checkedAt: Date()))
        XCTAssertEqual(scroll.contentView.bounds.origin.y, 900, accuracy: 1)
        XCTAssertTrue(notes.string.hasPrefix("Paragraph 1\n"))
        XCTAssertNotEqual(freshness.stringValue, before, "The check date must still be refreshed")
    }
    func testChangedNotesReplaceTheTextAndReturnToTheTop() throws {
        let controller = ReleaseNotesViewController(); let (window, notes, scroll) = try show(controller)
        controller.display(releaseNotesFor: app(notes: .html(string: longNotes)))
        window.layoutIfNeeded(); controller.view.layoutSubtreeIfNeeded()
        scroll.contentView.scroll(to: NSPoint(x: 0, y: 900))
        controller.display(releaseNotesFor: app(remote: "3.0", notes: .html(string: "<p>Third version</p>" + longNotes)))
        XCTAssertTrue(notes.string.hasPrefix("Third version")); XCTAssertEqual(scroll.contentView.bounds.origin.y, 0, accuracy: 1)
    }

    private final class CountingProvider: ReleaseNotesProvider {
        var requests = 0
        var result: ReleaseNotes = .success(NSAttributedString(string: "Remote notes"))
        override func releaseNotes(for app: App, with completion: @escaping (ReleaseNotes) -> Void) { requests += 1; completion(result) }
    }
    private let remoteNotes = App.Update.ReleaseNotes.url(url: URL(string: "https://example.com/notes.html")!)

    func testUnchangedRemoteNotesAreDownloadedOnce() throws {
        let provider = CountingProvider(); let controller = ReleaseNotesViewController(releaseNotesProvider: provider); let (_, notes, _) = try show(controller)
        for _ in 0..<4 { controller.display(releaseNotesFor: app(notes: remoteNotes)) }
        XCTAssertEqual(provider.requests, 1); XCTAssertEqual(notes.string, "Remote notes")
        controller.display(releaseNotesFor: nil)
        controller.display(releaseNotesFor: app(notes: remoteNotes))
        XCTAssertEqual(provider.requests, 2, "Selecting the application again loads its notes again")
        XCTAssertEqual(notes.string, "Remote notes")
    }
    func testFailedDownloadIsRetriedByTheNextCheck() throws {
        let provider = CountingProvider(); let controller = ReleaseNotesViewController(releaseNotesProvider: provider); let (_, notes, _) = try show(controller)
        provider.result = .failure(URLError(.notConnectedToInternet))
        controller.display(releaseNotesFor: app(notes: remoteNotes))
        XCTAssertNotEqual(notes.string, "Remote notes")
        provider.result = .success(NSAttributedString(string: "Remote notes"))
        controller.display(releaseNotesFor: app(notes: remoteNotes))
        XCTAssertEqual(notes.string, "Remote notes")
    }
}

final class BackgroundScheduleTests: XCTestCase {
    private let now = Date(timeIntervalSinceReferenceDate: 800_000_000)
    private func next(_ frequency: CheckFrequency, last: TimeInterval? = nil, attempt: TimeInterval? = nil, snoozes: [TimeInterval] = []) -> TimeInterval? {
        BackgroundSchedule.nextDate(frequency: frequency, lastCheck: last.map(now.addingTimeInterval), lastAttempt: attempt.map(now.addingTimeInterval), snoozedUntil: snoozes.map(now.addingTimeInterval), now: now)?.timeIntervalSince(now)
    }
    func testNothingToDoNeedsNoWakeUp() { XCTAssertNil(next(.manual)); XCTAssertNil(next(.manual, last: -999_999)) }
    func testWakesWhenTheCheckIsDue() {
        XCTAssertEqual(next(.daily, last: -3_600), 82_800); XCTAssertEqual(next(.weekly, last: -86_400), 6 * 86_400)
    }
    func testEarliestSnoozeComesFirst() {
        XCTAssertEqual(next(.manual, snoozes: [7_200, 600]), 600); XCTAssertEqual(next(.daily, last: -3_600, snoozes: [600]), 600)
        XCTAssertEqual(next(.daily, last: -86_000, snoozes: [600]), 400)
    }
    func testMissedAttemptIsSpacedOut() { XCTAssertEqual(next(.daily, last: -90_000, attempt: -100), 200) }
    func testDatesFromTheFutureDoNotBlockChecks() { XCTAssertEqual(next(.daily, last: 500_000, attempt: 500_000).map { $0 < 0 }, true) }

    @MainActor func testTimerFiresOnceAtItsTarget() {
        let fired = expectation(description: "timer")
        let timer = DueTimer { fired.fulfill() }
        timer.schedule(Date().addingTimeInterval(0.2))
        wait(for: [fired], timeout: 3); XCTAssertNil(timer.fireDate)
    }
    @MainActor func testTimerIsKeptWhileItsTargetIsUnchanged() throws {
        let timer = DueTimer {}
        // Work already due must not be pushed back each time the inventory changes.
        timer.schedule(.distantPast, now: Date()); let first = try XCTUnwrap(timer.fireDate)
        timer.schedule(.distantPast, now: Date().addingTimeInterval(30)); XCTAssertEqual(timer.fireDate, first)
        XCTAssertEqual(first.timeIntervalSinceNow, BackgroundSchedule.minimumDelay, accuracy: 5)
        timer.schedule(Date().addingTimeInterval(86_400)); XCTAssertEqual(try XCTUnwrap(timer.fireDate).timeIntervalSinceNow, 86_400, accuracy: 5)
        timer.schedule(nil); XCTAssertNil(timer.fireDate)
    }
}

final class DeclaredTeamTests: XCTestCase {
    func testDeclaredTeamMatchesTheVerifiedOneUntilTheBundleIsAltered() async throws {
        try await Task.detached {
            let copy = FileManager.default.temporaryDirectory.appendingPathComponent("Squamifer-signature-" + UUID().uuidString + ".app")
            defer { try? FileManager.default.removeItem(at: copy) }
            try FileManager.default.copyItem(at: Bundle.main.bundleURL, to: copy)
            let team = try InstallationValidator.teamIdentifier(at: copy)
            XCTAssertEqual(InstallationValidator.declaredTeamIdentifier(at: copy), team)
            try Data("altered".utf8).write(to: copy.appendingPathComponent("Contents/Resources/altered.txt"))
            // The quick reading cannot notice this, which is why installation never relies on it.
            XCTAssertEqual(InstallationValidator.declaredTeamIdentifier(at: copy), team)
            XCTAssertThrowsError(try InstallationValidator.teamIdentifier(at: copy))
        }.value
    }
    func testAlteredApplicationIsRefusedBeforeInstallation() async throws {
        let copy = FileManager.default.temporaryDirectory.appendingPathComponent("Squamifer-refusal-" + UUID().uuidString + ".app")
        defer { try? FileManager.default.removeItem(at: copy) }
        let team = try await Task.detached {
            try FileManager.default.copyItem(at: Bundle.main.bundleURL, to: copy)
            // Readable, expected identity and version, declared team: only the seal is broken.
            let plist = copy.appendingPathComponent("Contents/Info.plist")
            var info = try XCTUnwrap(PropertyListSerialization.propertyList(from: Data(contentsOf: plist), format: nil) as? [String: Any])
            info["CFBundleIdentifier"] = "fr.squamifer.altered"; info["CFBundleShortVersionString"] = "1.0"; info["CFBundleVersion"] = "1"
            try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0).write(to: plist)
            XCTAssertNotNil(BundleCollector.bundle(forAppAt: copy))
            return try XCTUnwrap(InstallationValidator.declaredTeamIdentifier(at: copy))
        }.value
        let operation = SparkleUpdateOperation(bundleIdentifier: "fr.squamifer.altered", appIdentifier: copy)
        operation.originalVersion = Version(versionNumber: "1.0", buildNumber: "1"); operation.expectedTeamIdentifier = team
        let done = expectation(description: "refused"); operation.completionBlock = { done.fulfill() }
        operation.start(); await fulfillment(of: [done], timeout: 10)
        guard case InstallationValidationError.invalidSignature? = operation.error as? InstallationValidationError else { return XCTFail("\(String(describing: operation.error))") }
    }
    /// Plays the end of a Sparkle check for a copy of the test host, which is signed and carries a public key.
    @MainActor private func offeredUpdate(altered: Bool) async throws -> App.Update {
        let copy = FileManager.default.temporaryDirectory.appendingPathComponent("Squamifer-offer-" + UUID().uuidString + ".app")
        defer { try? FileManager.default.removeItem(at: copy) }
        try FileManager.default.copyItem(at: Bundle.main.bundleURL, to: copy)
        if altered { try Data("altered".utf8).write(to: copy.appendingPathComponent("Contents/Resources/altered.txt")) }
        let bundle = App.Bundle(version: Version(versionNumber: "1.0", buildNumber: "1"), name: "Offer", bundleIdentifier: "fr.squamifer.offer", fileURL: copy, source: .sparkle)
        let done = expectation(description: "checked")
        nonisolated(unsafe) var result: Result<App.Update, Error>?
        let operation = SparkleUpdateCheckerOperation(with: bundle, repository: nil) { result = $0; done.fulfill() }
        operation.publisherTeam = InstallationValidator.declaredTeamIdentifier(at: copy)
        let item = try XCTUnwrap(SUAppcastItem(dictionary: ["title": "9.0", "enclosure": ["url": "https://example.com/Offer.zip", "sparkle:version": "9", "sparkle:shortVersionString": "9.0", "length": "10", "sparkle:edSignature": "c2lnbmF0dXJl"]]))
        operation.showUpdateNotFoundWithError(NSError(domain: SUSparkleErrorDomain, code: Int(SUError.noUpdateError.rawValue), userInfo: [SPULatestAppcastItemFoundKey: item])) {}
        await fulfillment(of: [done], timeout: 20)
        return try XCTUnwrap(result).get()
    }
    @MainActor func testOnlyIntactApplicationsAreOfferedIntegratedInstallation() async throws {
        let intact = try await offeredUpdate(altered: false); XCTAssertTrue(intact.updateAvailable); XCTAssertTrue(intact.usesBuiltInUpdater)
        let altered = try await offeredUpdate(altered: true); XCTAssertTrue(altered.updateAvailable); XCTAssertFalse(altered.usesBuiltInUpdater)
    }
    func testUnsignedBundleDeclaresNothing() { XCTAssertNil(InstallationValidator.declaredTeamIdentifier(at: FileManager.default.temporaryDirectory.appendingPathComponent("Missing.app"))) }
}

final class DirectoryMonitoringTests: XCTestCase {
    private var root: URL!
    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("Squamifer-directory-test-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root.appendingPathComponent("Suite"), withIntermediateDirectories: true)
    }
    override func tearDownWithError() throws { try FileManager.default.removeItem(at: root) }
    private func install(_ path: String, version: String) throws {
        let contents = root.appendingPathComponent(path).appendingPathComponent("Contents")
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        let plist = ["CFBundleName": "Fixture", "CFBundleIdentifier": "fr.fixture." + version.replacingOccurrences(of: ".", with: "-"), "CFBundlePackageType": "APPL", "CFBundleShortVersionString": version]
        try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0).write(to: contents.appendingPathComponent("Info.plist"), options: .atomic)
    }
    private func wait(for directory: AppDirectory, _ description: String, until condition: @escaping ([App.Bundle]) -> Bool) {
        let limit = Date().addingTimeInterval(6)
        while !condition(directory.bundles), Date() < limit { Thread.sleep(forTimeInterval: 0.02) }
        XCTAssertTrue(condition(directory.bundles), description)
    }

    func testOnlyChangesThatMatterTriggerAScan() {
        func relevant(_ path: String, flags: Int = 0) -> Bool { AppDirectory.affectsInventory("/Applications" + path, root: "/Applications", flags: FSEventStreamEventFlags(flags)) }
        for path in ["", "/", "/Suite/", "/Suite/Tool.app", "/Tool.app/Contents/", "/Suite/Tool.APP/Contents"] { XCTAssertTrue(relevant(path), path) }
        for path in ["/Tool.app/Contents/MacOS/", "/Tool.app/Contents/Resources/fr.lproj/", "/Suite/Tool.app/Contents/Frameworks/Helper.app/Contents/", "/Setapp/Tool.app"] { XCTAssertFalse(relevant(path), path) }
        XCTAssertTrue(relevant("/Tool.app/Contents/MacOS/", flags: kFSEventStreamEventFlagMustScanSubDirs))
        XCTAssertTrue(relevant("", flags: kFSEventStreamEventFlagRootChanged))
    }
    func testScanAndMonitoringShareTheSameDepth() throws {
        // Unity's layout: editors at level 5, player templates and tens of thousands of files far below.
        try install("Unity/Hub/Editor/6000/Unity.app", version: "1.0")
        try install("1/2/3/4/5/Edge.app", version: "2.0"); try install("1/2/3/4/5/6/Template.app", version: "3.0")
        XCTAssertEqual(Set(BundleCollector.collectBundles(at: root).compactMap(\.version.versionNumber)), ["1.0", "2.0"])
        func relevant(_ path: String) -> Bool { AppDirectory.affectsInventory("/Applications" + path, root: "/Applications") }
        XCTAssertTrue(relevant("/Unity/Hub/Editor/6000/")); XCTAssertTrue(relevant("/Unity/Hub/Editor/6000/Unity.app/Contents/"))
        XCTAssertTrue(relevant("/1/2/3/4/5/")); XCTAssertTrue(relevant("/1/2/3/4/5/Edge.app/Contents/"))
        XCTAssertFalse(relevant("/1/2/3/4/5/6/")); XCTAssertFalse(relevant("/1/2/3/4/5/6/Template.app/Contents/"))
    }
    func testUnrelatedChangesDoNotNotify() throws {
        try install("Suite/Fixture.app", version: "1.0")
        let first = expectation(description: "initial scan"); let extra = expectation(description: "no change"); extra.isInverted = true
        nonisolated(unsafe) var calls = 0
        let directory = AppDirectory(url: root) { DispatchQueue.main.async { calls += 1; if calls == 1 { first.fulfill() } else { extra.fulfill() } } }
        wait(for: [first], timeout: 6)
        try Data("log".utf8).write(to: root.appendingPathComponent("Suite/notes.txt"))
        wait(for: [extra], timeout: 1.5); XCTAssertEqual(directory.bundles.count, 1)
    }
    func testApplicationAddedInSubfolderIsFound() throws {
        let directory = AppDirectory(url: root) {}
        wait(for: directory, "initial scan") { $0.isEmpty }
        Thread.sleep(forTimeInterval: 0.3)
        try install("Suite/Fixture.app", version: "1.0")
        wait(for: directory, "nested application") { $0.count == 1 }
    }
    func testApplicationUpdatedInPlaceInSubfolderIsFound() throws {
        try install("Suite/Fixture.app", version: "1.0")
        let directory = AppDirectory(url: root) {}
        wait(for: directory, "initial scan") { $0.first?.version.versionNumber == "1.0" }
        Thread.sleep(forTimeInterval: 0.3)
        try install("Suite/Fixture.app", version: "2.0")
        wait(for: directory, "nested update") { $0.first?.version.versionNumber == "2.0" }
    }
    func testApplicationRemovedFromTopLevelIsForgotten() throws {
        try install("Fixture.app", version: "1.0")
        let directory = AppDirectory(url: root) {}
        wait(for: directory, "initial scan") { $0.count == 1 }
        try FileManager.default.removeItem(at: root.appendingPathComponent("Fixture.app"))
        wait(for: directory, "removal") { $0.isEmpty }
    }
}
