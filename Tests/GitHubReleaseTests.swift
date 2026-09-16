// Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
import XCTest
@testable import SquamiferUpdate

final class GitHubReleaseTests: XCTestCase {
    private func data(tag: String = "v1.2.0", url: String? = nil, draft: Bool = false, prerelease: Bool = false) throws -> Data {
        try JSONSerialization.data(withJSONObject: ["tag_name": tag, "html_url": url ?? "https://github.com/Squamifer/SquamiferUpdate/releases/tag/\(tag)", "draft": draft, "prerelease": prerelease])
    }
    func testNumericVersionOrdering() throws {
        XCTAssertLessThan(try XCTUnwrap(PublicReleaseVersion("v1.9.9")), try XCTUnwrap(PublicReleaseVersion("1.10.0")))
        XCTAssertLessThan(try XCTUnwrap(PublicReleaseVersion("1.99.99")), try XCTUnwrap(PublicReleaseVersion("2.0.0")))
        XCTAssertEqual(PublicReleaseVersion("v1.0.0"), PublicReleaseVersion("1.0.0"))
    }
    func testMalformedAndPrereleaseVersionTagsRejected() {
        for tag in ["", "v1.0", "1.0.0-beta.1", "1.0.0+build", "1.0.0/path", "01.0.0", "1.-1.0", "1.0.０", String(repeating: "9", count: 100) + ".0.0"] {
            XCTAssertNil(PublicReleaseVersion(tag), tag)
        }
    }
    func testPublicReleaseUsesOnlyOwnedRepositoryURL() throws {
        let release = try GitHubReleaseChecker.parse(data())
        XCTAssertEqual(release.version.string, "1.2.0")
        XCTAssertEqual(release.pageURL.absoluteString, "https://github.com/Squamifer/SquamiferUpdate/releases/tag/v1.2.0")
        for url in ["https://evil.test/release", "https://github.com/another/project/releases/tag/v1.2.0", "http://github.com/Squamifer/SquamiferUpdate/releases/tag/v1.2.0", "https://github.com/Squamifer/SquamiferUpdate/releases/tag/v1.2.0?redirect=evil"] {
            XCTAssertThrowsError(try GitHubReleaseChecker.parse(data(url: url)))
        }
    }
    func testDraftAndPrereleaseMetadataRejected() throws {
        XCTAssertThrowsError(try GitHubReleaseChecker.parse(data(draft: true)))
        XCTAssertThrowsError(try GitHubReleaseChecker.parse(data(prerelease: true)))
        XCTAssertThrowsError(try GitHubReleaseChecker.parse(Data("{}".utf8)))
        XCTAssertThrowsError(try GitHubReleaseChecker.parse(Data(repeating: 0, count: 1_000_001)))
    }
    func testMissingReleaseAndRateLimitAreNotReportedAsUpToDate() throws {
        for status in [404, 403, 429, 500] {
            let response = try XCTUnwrap(HTTPURLResponse(url: GitHubReleaseChecker.endpoint, statusCode: status, httpVersion: nil, headerFields: nil))
            XCTAssertThrowsError(try GitHubReleaseChecker.validate(response))
        }
        let response = try XCTUnwrap(HTTPURLResponse(url: GitHubReleaseChecker.endpoint, statusCode: 200, httpVersion: nil, headerFields: nil))
        XCTAssertNoThrow(try GitHubReleaseChecker.validate(response))
    }
}
