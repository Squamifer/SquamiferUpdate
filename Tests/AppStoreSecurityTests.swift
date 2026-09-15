// Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
import XCTest
import Security
@testable import SquamiferUpdate

final class AppStoreSecurityTests: XCTestCase {
    private var entry: [String: Any] {
        ["bundleId": "fr.fixture.app", "version": "2.0", "releaseNotes": "<script>alert(1)</script>\nChanges", "currentVersionReleaseDate": "2026-09-10T08:10:11.123Z", "trackViewUrl": "https://apps.apple.com/fr/app/id12345", "trackId": 12345, "minimumOsVersion": "13.0"]
    }
    private func parse(_ entries: [[String: Any]]) throws -> AppStoreEntry {
        try AppStoreUpdateCheckerOperation.parse(JSONSerialization.data(withJSONObject: ["results": entries]), expectedBundleIdentifier: "fr.fixture.app")
    }
    func testAppStoreRequiresExactBundleID() {
        var wrong = entry; wrong["bundleId"] = "other.publisher"
        XCTAssertThrowsError(try parse([wrong]))
    }
    func testAppStoreRejectsAmbiguousAndMissingResults() {
        XCTAssertThrowsError(try parse([entry, entry])); XCTAssertThrowsError(try parse([]))
    }
    func testAppStoreRejectsNonAppleInsecureAndCredentialURLs() {
        for url in ["https://apps.apple.com.evil.test/id123", "http://apps.apple.com/id123", "https://secret@apple.com/id123", "file:///Applications/App.app"] {
            var item = entry; item["trackViewUrl"] = url; XCTAssertThrowsError(try parse([item]))
        }
    }
    func testAppStoreBuildsFixedExternalURLFromNumericID() throws {
        XCTAssertEqual(try parse([entry]).pageURL.absoluteString, "macappstore://apps.apple.com/app/id12345")
    }
    func testAppStoreEscapesNotesAndParsesFractionalDate() throws {
        let parsed = try parse([entry]); XCTAssertNotNil(parsed.date)
        XCTAssertEqual(parsed.releaseNotesContent, "&lt;script&gt;alert(1)&lt;/script&gt;<br>Changes")
    }
    func testAppStoreUnknownDateRemainsUnknown() throws {
        var item = entry; item["currentVersionReleaseDate"] = "invalid"; XCTAssertNil(try parse([item]).date)
    }
    func testAppStoreParsesDateWithoutFractionalSeconds() throws {
        var item = entry; item["currentVersionReleaseDate"] = "2026-09-10T08:10:11Z"; XCTAssertNotNil(try parse([item]).date)
    }
    func testPrivilegedRegistrationIsDisabled() {
        XCTAssertThrowsError(try InstallHelper.verifyAvailability())
        XCTAssertThrowsError(try InstallHelper.installHelper())
        XCTAssertThrowsError(try AppStoreUpdateOperation.prepareForUpdates())
    }
    func testCallerPolicyRejectsRequirementInjectionAndMissingTeam() {
        for team in ["", "short", "lowercase1", "ABCDEFGHIJ\" or true", "ABCDEFGHIJK"] { XCTAssertNil(CallerIdentityPolicy.requirement(team: team)) }
    }
    func testCallerPolicyMatchesActualSignedHostAndRejectsOtherTeam() async throws {
        // Static code validation performs disk I/O; keep the signed-host probe off the UI thread.
        try await Task.detached {
        let url = Bundle.main.bundleURL
        let team = try InstallationValidator.teamIdentifier(at: url)
        var code: SecStaticCode?
        XCTAssertEqual(SecStaticCodeCreateWithPath(url as CFURL, [], &code), errSecSuccess)
        let signedCode = try XCTUnwrap(code)
        for (candidate, matches) in [(team, true), (team == "AAAAAAAAAA" ? "BBBBBBBBBB" : "AAAAAAAAAA", false)] {
            let value = try XCTUnwrap(CallerIdentityPolicy.requirement(team: candidate))
            var requirement: SecRequirement?
            XCTAssertEqual(SecRequirementCreateWithString(value as CFString, [], &requirement), errSecSuccess)
            let result = SecStaticCodeCheckValidity(signedCode, SecCSFlags(rawValue: kSecCSStrictValidate), requirement)
            XCTAssertEqual(result == errSecSuccess, matches)
        }
        }.value
    }
}
