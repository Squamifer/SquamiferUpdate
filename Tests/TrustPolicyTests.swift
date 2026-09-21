// Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
import XCTest
import CryptoKit
@testable import SquamiferUpdate

final class TrustPolicyTests: XCTestCase {
    private final class DeferredFailureOperation: StatefulOperation, @unchecked Sendable {
        var executed = false
        override func execute() { executed = true; finish() }
        override func finish() { DispatchQueue.main.async { self.complete() } }
        private func complete() { super.finish() }
    }
    func testFailureBeforeStartCannotRunWhileCompletionIsDeferred() {
        let op = DeferredFailureOperation(), done = expectation(description: "deferred failure")
        op.completionBlock = { done.fulfill() }
        op.finish(with: URLError(.cannotWriteToFile)); op.start()
        wait(for: [done], timeout: 3)
        XCTAssertFalse(op.executed); XCTAssertNotNil(op.error)
    }
    private var root: URL!
    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("Squamifer-trust-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }
    override func tearDownWithError() throws { try FileManager.default.removeItem(at: root) }
    private func metadata(hash: String, type: DirectUpdateMetadata.PackageType = .zip) -> DirectUpdateMetadata {
        .init(bundleIdentifier: "fr.fixture.app", publisherTeam: "FIXTURE123", version: "2.0", build: nil, downloadURL: URL(string: "https://example.com/app.zip")!, sha256: hash, packageType: type)
    }
    func testSparkleRequiresHTTPSKeyPublisherAndNonMajorUpdate() {
        let url = URL(string: "https://example.com/app.zip"), key = Data(repeating: 1, count: 32).base64EncodedString()
        XCTAssertTrue(SparkleInstallationPolicy.canInstall(url: url, publicKey: key, publisherTeam: "FIXTURE123", isMajorUpgrade: false))
        XCTAssertFalse(SparkleInstallationPolicy.canInstall(url: url, publicKey: key, publisherTeam: nil, isMajorUpgrade: false))
        XCTAssertFalse(SparkleInstallationPolicy.canInstall(url: url, publicKey: "bad", publisherTeam: "FIXTURE123", isMajorUpgrade: false))
        XCTAssertFalse(SparkleInstallationPolicy.canInstall(url: url, publicKey: key, publisherTeam: "FIXTURE123", isMajorUpgrade: true))
        XCTAssertFalse(SparkleInstallationPolicy.canInstall(url: URL(string: "http://example.com/app.zip"), publicKey: key, publisherTeam: "FIXTURE123", isMajorUpgrade: false))
    }
    func testSparkleRejectsChangedBuildEvenWithSameMarketingVersion() {
        let version = Version(versionNumber: "2.0", buildNumber: "20")
        XCTAssertTrue(SparkleInstallationPolicy.matches(expected: version, displayVersion: "2.0", buildVersion: "20"))
        XCTAssertFalse(SparkleInstallationPolicy.matches(expected: version, displayVersion: "2.0", buildVersion: "21"))
        XCTAssertFalse(SparkleInstallationPolicy.matches(expected: version, displayVersion: "3.0", buildVersion: "20"))
        XCTAssertFalse(SparkleInstallationPolicy.matches(expected: nil, displayVersion: "2.0", buildVersion: "20"))
    }
    func testSparkleRefusesUnsignedTargetBeforeStartingUpdater() throws {
        let op = SparkleUpdateOperation(bundleIdentifier: "fr.fixture.app", appIdentifier: root.appendingPathComponent("Missing.app"))
        op.originalVersion = Version(versionNumber: "1.0", buildNumber: nil); op.expectedTeamIdentifier = "FIXTURE123"
        let done = expectation(description: "preflight refused"); op.completionBlock = { done.fulfill() }
        op.start(); wait(for: [done], timeout: 3); XCTAssertNotNil(op.error)
    }
    func testReleaseNotesStripActiveResourcesAndKeepParagraphs() {
        let text = ReleaseNotesText.plain("<style>body{}</style><script>secret()</script><p>First &amp; second</p><img src='file:///secret'><p>Next<br>line</p>")
        XCTAssertEqual(text, "First & second\nNext\nline")
        XCTAssertFalse(text.contains("secret")); XCTAssertFalse(text.contains("file://"))
    }
    func testReleaseNotesDecodedMarkupRemainsPlainText() {
        XCTAssertEqual(ReleaseNotesText.plain("&lt;script&gt;example&lt;/script&gt;"), "<script>example</script>")
    }
    func testReleaseNotesSizeIsBounded() { XCTAssertEqual(ReleaseNotesText.plain(String(repeating: "x", count: 300_000)).count, 200_000) }
    func testDirectInstallerIsNotEnabled() { XCTAssertFalse(DirectDownloadProvider.isEnabled) }
    func testSelfUpdateRequiresExplicitOwnFeedAndKey() {
        var config: [String: Any] = ["CFBundleIdentifier": "fr.squamifer.Update", "SquamiferSelfUpdateEnabled": true,
                                   "SUFeedURL": SelfUpdateConfiguration.feed, "SUPublicEDKey": SelfUpdateConfiguration.publicKey, "SURequireSignedFeed": true, "SUVerifyUpdateBeforeExtraction": true, "SUSignedFeedFailureExpirationInterval": 0]
        XCTAssertTrue(SelfUpdateConfiguration.canEnable(config))
        for feed in ["https://github.com/attacker/SquamiferUpdate/releases/latest/download/appcast.xml", "https://github.com/Squamifer/SquamiferUpdate/releases/latest/download/appcast.xml?other=feed", "https://max.codes/latest/update.xml", "http://updates.squamifer.fr/update.xml", "https://squamifer.fr.attacker.example/update.xml", "https://user:pass@squamifer.fr/update.xml"] {
            var invalid = config; invalid["SUFeedURL"] = feed
            XCTAssertFalse(SelfUpdateConfiguration.canEnable(invalid))
        }
        config["SquamiferSelfUpdateEnabled"] = false
        XCTAssertFalse(SelfUpdateConfiguration.canEnable(config))
        config["SquamiferSelfUpdateEnabled"] = true; config["SUPublicEDKey"] = ""
        XCTAssertFalse(SelfUpdateConfiguration.canEnable(config))
    }
    func testCurrentBuildNeverEnablesOwnUpdater() {
        XCTAssertFalse(SelfUpdateConfiguration.canEnable(Bundle.main.infoDictionary ?? [:]))
        XCTAssertFalse(SelfUpdateController().isEnabled)
    }
    func testDirectMetadataPinsIdentityPublisherAndNewerVersion() throws {
        let app = root.appendingPathComponent("Fixture.app")
        try FileManager.default.createDirectory(at: app.appendingPathComponent("Contents"), withIntermediateDirectories: true)
        let plist = ["CFBundlePackageType": "APPL", "CFBundleIdentifier": "fr.fixture.app", "CFBundleName": "Fixture", "CFBundleShortVersionString": "1.0"]
        try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0).write(to: app.appendingPathComponent("Contents/Info.plist"))
        let installed = try XCTUnwrap(BundleCollector.bundle(forAppAt: app)), valid = metadata(hash: String(repeating: "a", count: 64))
        XCTAssertNoThrow(try valid.validate(installed: installed, verifiedPublisherTeam: "FIXTURE123"))
        XCTAssertThrowsError(try valid.validate(installed: installed, verifiedPublisherTeam: "OTHER12345"))
        let encoded = try JSONEncoder().encode(valid)
        for (key, value) in [("bundleIdentifier", "another.app"), ("version", "0.5"), ("downloadURL", "http://example.com/app.zip"), ("sha256", "bad")] {
            var object = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any]); object[key] = value
            let changed = try JSONDecoder().decode(DirectUpdateMetadata.self, from: JSONSerialization.data(withJSONObject: object))
            XCTAssertThrowsError(try changed.validate(installed: installed, verifiedPublisherTeam: "FIXTURE123"))
        }
    }
    func testDirectArchiveRequiresMatchingSHAAndPackageType() throws {
        let data = Data([0x50, 0x4b, 0x03, 0x04]) + Data("controlled bytes".utf8), file = root.appendingPathComponent("fixture.zip")
        try data.write(to: file)
        let hash = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        XCTAssertNoThrow(try DirectDownloadPolicy.verifyArchive(file, metadata: metadata(hash: hash)))
        XCTAssertThrowsError(try DirectDownloadPolicy.verifyArchive(file, metadata: metadata(hash: String(repeating: "0", count: 64))))
        XCTAssertThrowsError(try DirectDownloadPolicy.verifyArchive(file, metadata: metadata(hash: hash, type: .dmg)))
        let link = root.appendingPathComponent("alias.zip"); try FileManager.default.createSymbolicLink(at: link, withDestinationURL: file)
        XCTAssertThrowsError(try DirectDownloadPolicy.verifyArchive(link, metadata: metadata(hash: hash)))
    }
    func testDirectMetadataRejectsPackageInstallers() throws {
        let encoded = try JSONEncoder().encode(metadata(hash: String(repeating: "a", count: 64)))
        let text = String(decoding: encoded, as: UTF8.self).replacingOccurrences(of: "\"zip\"", with: "\"pkg\"")
        XCTAssertThrowsError(try JSONDecoder().decode(DirectUpdateMetadata.self, from: Data(text.utf8)))
    }
    func testDisabledGatekeeperIsNotNotarizationEvidence() {
        XCTAssertFalse(DirectDownloadPolicy.acceptsGatekeeperEvidence(status: 0, output: "accepted override=security disabled"))
        XCTAssertFalse(DirectDownloadPolicy.acceptsGatekeeperEvidence(status: 0, output: "accepted source=Developer ID"))
        XCTAssertFalse(DirectDownloadPolicy.acceptsGatekeeperEvidence(status: 1, output: "source=Notarized Developer ID"))
        XCTAssertTrue(DirectDownloadPolicy.acceptsGatekeeperEvidence(status: 0, output: "accepted\nsource=Notarized Developer ID"))
    }
}
