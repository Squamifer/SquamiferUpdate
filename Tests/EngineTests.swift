// Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
import XCTest
@testable import SquamiferUpdate

final class EngineTests: XCTestCase {
    private var directory: URL!
    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("Squamifer-fixture-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }
    override func tearDownWithError() throws { try FileManager.default.removeItem(at: directory) }

    @discardableResult private func fixture(name: String = "Fixture", version: String? = "1.0", build: String? = "10", identifier: String = "fr.fixture.app") throws -> URL {
        let url = directory.appendingPathComponent(name + ".app")
        try FileManager.default.createDirectory(at: url.appendingPathComponent("Contents"), withIntermediateDirectories: true)
        var plist: [String: Any] = ["CFBundleName": name, "CFBundleIdentifier": identifier, "CFBundlePackageType": "APPL"]
        plist["CFBundleShortVersionString"] = version; plist["CFBundleVersion"] = build
        try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0).write(to: url.appendingPathComponent("Contents/Info.plist"), options: .atomic)
        return url
    }
    private func bundle(_ url: URL) throws -> App.Bundle { try XCTUnwrap(BundleCollector.bundle(forAppAt: url)) }
    private func update(_ app: App.Bundle, action: App.Update.Action = .checkOnly) -> App.Update {
        App.Update(app: app, remoteVersion: Version(versionNumber: "2.0", buildNumber: "20"), minimumOSVersion: nil, source: .homebrew, date: nil, releaseNotes: nil, updateAction: action)
    }
    private var entryData: Data { Data(#"[{"token":"fixture","version":"2.0","artifacts":[{"app":["Fixture.app"]},{"uninstall":[{"quit":"fr.fixture.app"}]}]}]"#.utf8) }

    func testScannerReadsChangedVersionAtSameURL() throws {
        let url = try fixture(); XCTAssertEqual(try bundle(url).version.versionNumber, "1.0")
        try fixture(version: "2.0", build: "20")
        XCTAssertEqual(try bundle(url).version.versionNumber, "2.0")
    }
    func testScannerAcceptsOnlyShortVersion() throws { XCTAssertEqual(try bundle(fixture(build: nil)).version.versionNumber, "1.0") }
    func testScannerAcceptsOnlyBuildNumber() throws { XCTAssertEqual(try bundle(fixture(version: nil)).version.buildNumber, "10") }
    func testScannerRejectsMissingVersions() throws { XCTAssertNil(BundleCollector.bundle(forAppAt: try fixture(version: nil, build: nil))) }
    func testScannerRejectsInvalidPlist() throws {
        let url = try fixture(); try Data("invalid".utf8).write(to: url.appendingPathComponent("Contents/Info.plist"))
        XCTAssertNil(BundleCollector.bundle(forAppAt: url))
    }
    func testScannerExcludesManagerAndUpstream() throws {
        XCTAssertNil(BundleCollector.bundle(forAppAt: try fixture(identifier: "fr.squamifer.Update")))
        XCTAssertNil(BundleCollector.bundle(forAppAt: try fixture(identifier: "com.max-langer.Latest")))
    }
    func testScannerDoesNotDescendIntoApplications() throws {
        let outer = try fixture(); directory = outer.appendingPathComponent("Contents")
        try fixture(name: "Nested")
        let scanned = BundleCollector.collectBundles(at: outer.deletingLastPathComponent())
        XCTAssertEqual(scanned.count, 1)
        directory = outer.deletingLastPathComponent()
    }
    func testScannerDeduplicatesSymlinks() throws {
        let url = try fixture(); try FileManager.default.createSymbolicLink(at: directory.appendingPathComponent("Alias.app"), withDestinationURL: url)
        XCTAssertEqual(BundleCollector.collectBundles(at: directory).count, 1)
    }
    func testBundleHashMatchesEquality() throws {
        let url = try fixture(); let first = try bundle(url); let second = try bundle(url)
        XCTAssertEqual(first, second); XCTAssertEqual(Set([first, second]).count, 1)
        try fixture(version: "2.0"); XCTAssertEqual(Set([first, try bundle(url)]).count, 2)
    }
    func testPostInstallUpdateUsesFreshBundle() throws {
        let url = try fixture(); let original = try bundle(url)
        let app = App(bundle: original, update: .success(update(original)), isIgnored: false)
        XCTAssertTrue(app.updateAvailable)
        try fixture(version: "2.0", build: "20")
        XCTAssertFalse(app.with(bundle: try bundle(url)).updateAvailable)
    }
    func testStoreIgnoresLateNetworkResult() throws {
        let url = try fixture(); let original = try bundle(url); let store = AppDataStore()
        _ = store.set(appBundles: [original]); try fixture(version: "2.0", build: "20")
        let current = try bundle(url); store.refresh(current)
        let result = store.set(.success(update(original)), for: original)
        XCTAssertEqual(result.version.versionNumber, "2.0")
    }
    func testRemovedAppDoesNotCrashLateCheck() throws {
        let old = try bundle(fixture()); let store = AppDataStore(); _ = store.set(appBundles: [old]); _ = store.set(appBundles: [])
        _ = store.set(.success(update(old)), for: old)
        XCTAssertEqual(store.updatableApps.count, 0)
    }
    func testCapabilitiesDoNotConfuseExternalAndInstallable() throws {
        let b = try bundle(fixture())
        let external = App(bundle: b, update: .success(update(b, action: .external(label: "App Store", block: { _ in XCTFail() }))), isIgnored: false)
        XCTAssertEqual(external.capability, .externalUpdater); XCTAssertFalse(external.usesBuiltInUpdater)
        let internalApp = App(bundle: b, update: .success(update(b, action: .builtIn(block: { _ in }))), isIgnored: false)
        XCTAssertEqual(internalApp.capability, .installable)
        XCTAssertEqual(App(bundle: b, update: .success(update(b)), isIgnored: false).capability, .checkOnly)
    }
    func testBulkUpdateNeverRunsExternalAction() throws { let b = try bundle(fixture()); update(b, action: .external(label: "External", block: { _ in XCTFail() })).perform(isBulkUpdate: true) }
    func testValidationRejectsWrongBundleID() throws {
        XCTAssertThrowsError(try InstallationValidator.validate(at: fixture(), bundleIdentifier: "wrong", version: Version(versionNumber: "1.0", buildNumber: "10"), teamIdentifier: nil))
    }
    func testValidationRejectsWrongVersion() throws {
        XCTAssertThrowsError(try InstallationValidator.validate(at: fixture(), bundleIdentifier: "fr.fixture.app", version: Version(versionNumber: "2.0", buildNumber: "20"), teamIdentifier: nil))
    }
    func testValidationRejectsUnsignedPublisher() throws {
        XCTAssertThrowsError(try InstallationValidator.validate(at: fixture(), bundleIdentifier: "fr.fixture.app", version: Version(versionNumber: "1.0", buildNumber: "10"), teamIdentifier: "EXPECTED123"))
    }
    func testValidationAcceptsExactFixtureMetadataWithoutPublisherPolicy() throws {
        let result = try InstallationValidator.validate(at: fixture(), bundleIdentifier: "fr.fixture.app", version: Version(versionNumber: "1.0", buildNumber: "10"), teamIdentifier: nil)
        XCTAssertEqual(result.bundleIdentifier, "fr.fixture.app")
    }
    func testValidationRejectsMissingApplication() { XCTAssertThrowsError(try InstallationValidator.validate(at: directory.appendingPathComponent("Missing.app"), bundleIdentifier: "fr.fixture.app", version: Version(versionNumber: "1", buildNumber: nil), teamIdentifier: nil)) }
    func testHTTPSRejectsCredentialsAndHTTP() {
        XCTAssertFalse(NetworkPolicy.isHTTPS(URL(string: "http://example.com/feed")!)); XCTAssertFalse(NetworkPolicy.isHTTPS(URL(string: "https://user:password@example.com/feed")!))
        XCTAssertTrue(NetworkPolicy.isHTTPS(URL(string: "https://example.com/feed")!))
    }
    func testNetworkPreservesTimeoutError() {
        XCTAssertThrowsError(try NetworkPolicy.validate(data: nil, response: nil, error: URLError(.timedOut))) { XCTAssertEqual(($0 as NSError).code, NSURLErrorTimedOut) }
    }
    func testNetworkRejectsHTTPStatusAndLargeBody() {
        let url = URL(string: "https://example.com")!
        XCTAssertThrowsError(try NetworkPolicy.validate(data: Data("x".utf8), response: HTTPURLResponse(url: url, statusCode: 503, httpVersion: nil, headerFields: nil), error: nil))
        XCTAssertThrowsError(try NetworkPolicy.validate(data: Data(repeating: 0, count: 11), response: HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil), error: nil, maximumBytes: 10))
    }
    func testCatalogRequiresIdentityAndName() throws {
        let entries = try UpdateRepository.parse(entryData); let b = try bundle(fixture())
        XCTAssertEqual(UpdateRepository.match(b, entries: entries)?.token, "fixture")
        let wrong = try bundle(fixture(identifier: "other.publisher")); XCTAssertNil(UpdateRepository.match(wrong, entries: entries))
    }
    func testCatalogRejectsAmbiguousAssociation() throws {
        let entries = try UpdateRepository.parse(entryData); XCTAssertNil(UpdateRepository.match(try bundle(fixture()), entries: entries + entries))
    }
    func testCatalogMalformedInputDoesNotCrash() { XCTAssertThrowsError(try UpdateRepository.parse(Data("not json".utf8))) }
    func testCatalogKeepsValidEntriesBesideMalformedItem() throws {
        let text = String(decoding: entryData, as: UTF8.self).dropLast() + ",{}]"
        XCTAssertEqual(try UpdateRepository.parse(Data(text.utf8)).count, 1)
    }
    func testUnicodeVersionParsingUsesUTF16Ranges() { XCTAssertEqual(VersionParser.parse(versionNumber: "😀1.2"), "😀1.2") }
    func testTrailingNonzeroVersionComponentIsNewer() {
        XCTAssertTrue(Version(versionNumber: "1.0.1", buildNumber: nil) > Version(versionNumber: "1", buildNumber: nil))
    }
    func testPrereleaseSortsBeforeRelease() {
        XCTAssertTrue(Version(versionNumber: "2.0b1", buildNumber: nil) < Version(versionNumber: "2.0", buildNumber: nil))
    }
    func testSparklePendingProgressCannotRegressExtraction() {
        let op = SparkleUpdateOperation(bundleIdentifier: "fr.fixture.app", appIdentifier: directory.appendingPathComponent("Fixture.app"))
        op.showDownloadDidReceiveExpectedContentLength(100)
        op.showDownloadDidReceiveData(ofLength: 20)
        op.showDownloadDidStartExtractingUpdate()
        let drained = expectation(description: "progress coalescer drained")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { drained.fulfill() }
        wait(for: [drained], timeout: 2)
        if case .extracting = op.progressState {} else { XCTFail("Late download progress replaced extraction") }
    }
    func testSparkleCancellationRunsCallbackOnceOnMain() {
        let op = SparkleUpdateOperation(bundleIdentifier: "fr.fixture.app", appIdentifier: directory.appendingPathComponent("Fixture.app"))
        let done = expectation(description: "cancelled")
        var count = 0
        op.showDownloadInitiated { XCTAssertTrue(Thread.isMainThread); count += 1 }
        DispatchQueue.global().async { op.cancel(); op.cancel(); DispatchQueue.main.async { done.fulfill() } }
        wait(for: [done], timeout: 2)
        XCTAssertEqual(count, 1)
    }
    func testOverlongVersionIsUnavailable() { XCTAssertNil(VersionParser.parse(versionNumber: String(repeating: "1", count: 513))) }
    func testVersionWordPrefixDoesNotLeaveTruncatedText() {
        XCTAssertEqual(VersionParser.parse(versionNumber: "Version 6000.5.8f1"), "6000.5.8f1")
        XCTAssertEqual(VersionParser.parse(versionNumber: "version 6000.5.8f1"), "6000.5.8f1")
        XCTAssertEqual(VersionParser.parse(versionNumber: "development"), "development")
    }

    func testAsynchronousOperationWaitsForExplicitFinish() {
        let op = ControlledOperation(); op.start(); XCTAssertTrue(op.isExecuting); XCTAssertFalse(op.isFinished)
        op.finish(); XCTAssertTrue(op.isFinished); XCTAssertFalse(op.isExecuting)
    }
    func testCancelledOperationNeverExecutes() { let op = ControlledOperation(); op.cancel(); op.start(); XCTAssertFalse(op.executed); XCTAssertTrue(op.isFinished) }
    func testRepeatedFinishKeepsFirstError() {
        let op = ControlledOperation(); op.start(); op.finish(with: URLError(.timedOut)); op.finish(with: URLError(.cancelled))
        XCTAssertEqual((op.error as NSError?)?.code, NSURLErrorTimedOut)
    }
    func testQueueKeepsTerminalFailure() {
        let queue = UpdateQueue(history: nil); let op = ImmediateUpdate(bundleIdentifier: "fr.fixture.app", appIdentifier: directory.appendingPathComponent("Fixture.app"))
        let done = expectation(description: "terminal error")
        let observer = NSObject(); var notified = false
        queue.addObserver(observer, to: op.appIdentifier) { state in
            if case .error = state, !notified { notified = true; done.fulfill() }
        }
        queue.addOperation(op); wait(for: [done], timeout: 3)
        if case .error = queue.state(for: op.appIdentifier) {} else { XCTFail("Terminal error lost") }
        queue.removeObserver(observer, for: op.appIdentifier)
    }
    func testPostInstallRescanRejectsUnchangedVersion() throws {
        let url = try fixture(); let op = UpdateOperation(bundleIdentifier: "fr.fixture.app", appIdentifier: url)
        op.expectedVersion = Version(versionNumber: "2.0", buildNumber: "20")
        let done = expectation(description: "validation finished"); op.completionBlock = { done.fulfill() }
        op.finish(); wait(for: [done], timeout: 3)
        XCTAssertNotNil(op.error); XCTAssertNil(op.validatedBundle)
    }
    func testRepeatedFinishCannotBypassPostInstallValidation() throws {
        let op = UpdateOperation(bundleIdentifier: "fr.fixture.app", appIdentifier: try fixture())
        op.expectedVersion = Version(versionNumber: "2.0", buildNumber: "20")
        let done = expectation(description: "validation failed"); op.completionBlock = { done.fulfill() }
        op.finish(); op.finish()
        XCTAssertFalse(op.isFinished)
        wait(for: [done], timeout: 3); XCTAssertNotNil(op.error)
    }
    func testLateProgressFromOldOperationCannotOverwriteRetry() {
        let queue = UpdateQueue(history: nil), url = directory.appendingPathComponent("Retry.app")
        let first = ImmediateUpdate(bundleIdentifier: "fr.fixture.app", appIdentifier: url)
        let retry = UpdateOperation(bundleIdentifier: "fr.fixture.app", appIdentifier: url)
        let done = expectation(description: "first complete")
        // Keep the old operation in the queue's active map after isFinished becomes true.
        // This makes the completion/admission race deterministic across SDK schedulers.
        let releaseCompletion = DispatchSemaphore(value: 0)
        first.completionBlock = { _ = releaseCompletion.wait(timeout: .now() + 3) }
        defer { releaseCompletion.signal() }
        let observer = NSObject(); var admitted = false
        queue.addObserver(observer, to: url) { state in
            if case .error = state, !admitted, !queue.contains(url) {
                admitted = true; queue.addOperation(retry)
                first.progressHandler?(url, .error(URLError(.cancelled)))
                if case .error = queue.state(for: url) { XCTFail("Old failure overwrote retry") }
                done.fulfill()
            }
        }
        queue.addOperation(first); wait(for: [done], timeout: 3)
        retry.cancel(); retry.finish(); queue.removeObserver(observer, for: url)
    }
}

private final class ControlledOperation: StatefulOperation, @unchecked Sendable {
    var executed = false
    override func execute() { executed = true }
}
private final class ImmediateUpdate: UpdateOperation, @unchecked Sendable {
    override func execute() { finish(with: URLError(.timedOut)) }
}
