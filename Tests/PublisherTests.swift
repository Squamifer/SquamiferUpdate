// Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
import AppKit
import XCTest
@testable import SquamiferUpdate

@MainActor final class PublisherTests: XCTestCase {
    private var defaults: UserDefaults!
    private var suite = ""
    /// What the signature says, changed by each test.
    private final class Signature: @unchecked Sendable { var reading = PublisherMonitor.Reading.unreadable; var count = 0 }
    private let signature = Signature()
    private let alpha = Publisher(team: "ALPHA00001", name: "Alpha Inc."), bravo = Publisher(team: "BRAVO00001", name: "Bravo GmbH")
    override func setUp() async throws { suite = "fr.squamifer.publisher." + UUID().uuidString; defaults = UserDefaults(suiteName: suite) }
    override func tearDown() async throws { defaults.removePersistentDomain(forName: suite) }

    private func monitor() -> PublisherMonitor {
        let signature = signature
        return PublisherMonitor(defaults: defaults, confirmationDelay: 0.05) { _ in signature.count += 1; return signature.reading }
    }
    private func bundle(_ version: String = "1.0") -> App.Bundle {
        App.Bundle(version: Version(versionNumber: version, buildNumber: nil), name: "Publisher Fixture", bundleIdentifier: "fr.squamifer.publisher", fileURL: URL(fileURLWithPath: "/nonexistent/Publisher Fixture.app"), source: .sparkle)
    }
    private func inspect(_ monitor: PublisherMonitor, _ bundle: App.Bundle) async -> PublisherChange? {
        await withCheckedContinuation { continuation in monitor.inspect([bundle]) { continuation.resume(returning: $0[bundle.identifier]) } }
    }
    private func app(_ change: PublisherChange?, updating: Bool = false, ignored: Bool = false) -> App {
        let bundle = bundle()
        let update = App.Update(app: bundle, remoteVersion: Version(versionNumber: updating ? "2.0" : "1.0", buildNumber: nil), minimumOSVersion: nil, source: .sparkle, date: nil, releaseNotes: nil, updateAction: .builtIn { _ in })
        return App(bundle: bundle, update: .success(update), isIgnored: ignored, checkedAt: Date(), publisherChange: change)
    }
    private func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }

    func testFirstPublisherIsAcceptedAndKeptAcrossLaunches() async {
        signature.reading = .identified(alpha)
        let first = await inspect(monitor(), bundle()); XCTAssertNil(first)
        signature.reading = .identified(bravo)
        let second = await inspect(monitor(), bundle("2.0")); XCTAssertEqual(second, PublisherChange(previous: alpha, current: bravo))
    }
    func testUnchangedApplicationIsNotReadAgain() async {
        signature.reading = .identified(alpha)
        _ = await inspect(monitor(), bundle()); XCTAssertEqual(signature.count, 1)
        _ = await inspect(monitor(), bundle()); XCTAssertEqual(signature.count, 1)
        _ = await inspect(monitor(), bundle("2.0")); XCTAssertEqual(signature.count, 2)
    }
    func testSamePublisherMayRenameItselfOrJoinTheAppStore() async {
        let monitor = monitor(); signature.reading = .identified(alpha); _ = await inspect(monitor, bundle())
        signature.reading = .identified(Publisher(team: alpha.team, name: nil))
        let store = await inspect(monitor, bundle("2.0")); XCTAssertNil(store)
        signature.reading = .identified(bravo)
        let change = await inspect(monitor, bundle("3.0")); XCTAssertEqual(change?.previous.name, "Alpha Inc.", "The last known name stays useful")
    }
    func testChangeRemainsUntilAcknowledged() async throws {
        let monitor = monitor(); signature.reading = .identified(alpha); _ = await inspect(monitor, bundle())
        signature.reading = .identified(bravo)
        let once = await inspect(monitor, bundle("2.0")); let change = try XCTUnwrap(once)
        let again = await inspect(self.monitor(), bundle("2.0")); XCTAssertEqual(again, change)
        monitor.acknowledge(change, for: bundle("2.0"))
        let after = await inspect(monitor, bundle("2.0")); XCTAssertNil(after)
        signature.reading = .identified(alpha)
        let back = await inspect(monitor, bundle("3.0")); XCTAssertEqual(back, PublisherChange(previous: bravo, current: alpha))
    }
    func testLostPublisherIsReportedButAnUnreadableApplicationIsNot() async throws {
        let monitor = monitor(); signature.reading = .identified(alpha); _ = await inspect(monitor, bundle())
        signature.reading = .unreadable
        let unreadable = await inspect(monitor, bundle("2.0")); XCTAssertNil(unreadable)
        signature.reading = .anonymous
        let lost = await inspect(monitor, bundle("2.0")); XCTAssertEqual(lost, PublisherChange(previous: alpha, current: nil))
        monitor.acknowledge(try XCTUnwrap(lost), for: bundle("2.0"))
        let accepted = await inspect(monitor, bundle("2.0")); XCTAssertNil(accepted)
    }
    func testApplicationBeingReplacedDoesNotRaiseAnAlert() async {
        let signature = signature
        signature.reading = .identified(alpha)
        let monitor = PublisherMonitor(defaults: defaults, confirmationDelay: 0.05) { _ in
            defer { if signature.count == 1 { signature.reading = .identified(Publisher(team: "ALPHA00001", name: "Alpha Inc.")) } }
            signature.count += 1; return signature.count == 2 ? .anonymous : signature.reading
        }
        _ = await inspect(monitor, bundle())
        let change = await inspect(monitor, bundle("2.0")); XCTAssertNil(change); XCTAssertEqual(signature.count, 3)
    }
    func testRealSignatures() async throws {
        try await Task.detached {
            let copy = FileManager.default.temporaryDirectory.appendingPathComponent("Squamifer-publisher-" + UUID().uuidString + ".app")
            defer { try? FileManager.default.removeItem(at: copy) }
            try FileManager.default.copyItem(at: Bundle.main.bundleURL, to: copy)
            guard case .identified(let publisher) = PublisherMonitor.reading(at: copy) else { return XCTFail("The test host is signed") }
            XCTAssertEqual(publisher.team, InstallationValidator.declaredTeamIdentifier(at: copy))
            let sign = Process(); sign.executableURL = URL(fileURLWithPath: "/usr/bin/codesign"); sign.arguments = ["--force", "--sign", "-", copy.path]; sign.standardError = FileHandle.nullDevice
            try sign.run(); sign.waitUntilExit(); XCTAssertEqual(sign.terminationStatus, 0)
            XCTAssertEqual(PublisherMonitor.reading(at: copy), .anonymous)
            XCTAssertEqual(PublisherMonitor.reading(at: copy.appendingPathComponent("missing")), .unreadable)
        }.value
        XCTAssertEqual(PublisherMonitor.name(in: "Developer ID Application: Example (Paris) Inc. (TEAM000001)", team: "TEAM000001"), "Example (Paris) Inc.")
        XCTAssertNil(PublisherMonitor.name(in: "Apple Mac OS Application Signing", team: "TEAM000001"))
    }

    func testStoreShowsTheChangeAndLeavesTheAppOutOfUpdateAll() async throws {
        let store = AppDataStore(defaults: defaults, publishers: monitor()); signature.reading = .identified(alpha)
        func settle(_ condition: @escaping () -> Bool) async { for _ in 0..<60 where !condition() { try? await Task.sleep(for: .milliseconds(25)) } }
        _ = store.set(appBundles: [bundle()]); await settle { self.signature.count == 1 }
        signature.reading = .identified(bravo)
        _ = store.set(appBundles: [bundle("1.1")]); await settle { store.snapshot.first?.publisherChange != nil }
        XCTAssertEqual(store.snapshot.first?.publisherChange?.current, bravo)
        let update = App.Update(app: bundle("1.1"), remoteVersion: Version(versionNumber: "2.0", buildNumber: nil), minimumOSVersion: nil, source: .sparkle, date: nil, releaseNotes: nil, updateAction: .builtIn { _ in })
        let checked = store.set(.success(update), for: bundle("1.1"))
        XCTAssertNotNil(checked.publisherChange, "A check must not hide the change"); XCTAssertTrue(store.updatableApps.isEmpty)
        store.acknowledgePublisher(of: checked)
        XCTAssertNil(store.snapshot.first?.publisherChange); XCTAssertEqual(store.updatableApps.count, 1)
    }
    func testListPutsItFirstUnlessIgnored() {
        let change = PublisherChange(previous: alpha, current: bravo)
        func titles(_ app: App) -> [String] { AppListSnapshot(withApps: [app], filterQuery: nil, scope: .updates).entries.compactMap { if case .section(let section) = $0 { section.title } else { nil } } }
        XCTAssertEqual(titles(app(change)), [NSLocalizedString("PublisherSection", comment: "")]); XCTAssertEqual(titles(app(change, updating: true)), [NSLocalizedString("PublisherSection", comment: "")])
        XCTAssertEqual(titles(app(nil)), []); XCTAssertEqual(titles(app(change, ignored: true)), [])
    }
    func testDetailExplainsBothPublishers() throws {
        let detail = ReleaseNotesViewController(); let views = descendants(detail.view)
        let text = try XCTUnwrap(views.first { $0.identifier?.rawValue == "detail.publisher" } as? NSTextField), group = try XCTUnwrap(text.superview)
        let button = try XCTUnwrap(views.first { $0.identifier?.rawValue == "detail.acknowledgePublisher" } as? NSButton)
        detail.display(releaseNotesFor: app(nil)); XCTAssertTrue(group.isHidden)
        detail.display(releaseNotesFor: app(PublisherChange(previous: alpha, current: bravo))); XCTAssertFalse(group.isHidden); XCTAssertNotNil(button.action)
        XCTAssertTrue(text.stringValue.contains("Alpha Inc.")); XCTAssertTrue(text.stringValue.contains("Bravo GmbH")); XCTAssertFalse(text.stringValue.contains("%")); XCTAssertFalse(text.stringValue.contains("Inc.."))
        detail.display(releaseNotesFor: app(PublisherChange(previous: Publisher(team: "ONE", name: "Same"), current: Publisher(team: "TWO", name: "Same"))))
        XCTAssertTrue(text.stringValue.contains("ONE")); XCTAssertTrue(text.stringValue.contains("TWO"))
        detail.display(releaseNotesFor: app(PublisherChange(previous: alpha, current: nil))); XCTAssertTrue(text.stringValue.contains("Alpha Inc.")); XCTAssertFalse(text.stringValue.contains("%"))
    }
    func testRowAndNotification() throws {
        let changed = app(PublisherChange(previous: alpha, current: bravo), updating: true), title = NSLocalizedString("PublisherChangedTitle", comment: "")
        let cell = UpdateCell(frame: NSRect(x: 0, y: 0, width: 320, height: 56)); let symbol = try XCTUnwrap(descendants(cell).compactMap { $0 as? NSImageView }.last)
        cell.app = changed; XCTAssertEqual(symbol.accessibilityLabel(), title); XCTAssertEqual(symbol.contentTintColor, .systemOrange); XCTAssertNotNil(symbol.image)
        let content = BackgroundActivityController.publisherNotification(for: [changed])
        XCTAssertEqual(content.title, title); XCTAssertTrue(content.body.contains("Publisher Fixture")); XCTAssertNil(content.sound)
    }
}
