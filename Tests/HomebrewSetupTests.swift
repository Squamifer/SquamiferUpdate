// Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
import AppKit
import XCTest
@testable import SquamiferUpdate

final class HomebrewSetupTests: XCTestCase {
    var root: URL!
    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("Squamifer-HomebrewSetup-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }
    override func tearDownWithError() throws { try FileManager.default.removeItem(at: root) }
    func releaseObject(tag: String = "7.0.9", size: Int64 = 128, digest: String = "sha256:" + String(repeating: "a", count: 64)) -> [String: Any] {
        ["tag_name": tag, "html_url": "https://github.com/Homebrew/brew/releases/tag/" + tag, "draft": false, "prerelease": false,
         "assets": [["name": "Homebrew.pkg", "size": size, "digest": digest, "browser_download_url": "https://github.com/Homebrew/brew/releases/download/\(tag)/Homebrew.pkg"]]]
    }
    func releaseData(_ object: [String: Any]? = nil) throws -> Data { try JSONSerialization.data(withJSONObject: object ?? releaseObject()) }
    func executable(_ body: String, permissions: Int = 0o700) throws -> URL {
        let path = root.appendingPathComponent("brew")
        try Data(("#!/bin/sh\n" + body).utf8).write(to: path)
        try FileManager.default.setAttributes([.posixPermissions: permissions], ofItemAtPath: path.path)
        return path
    }
    func testReleaseAcceptsOnlyTheExactOfficialPackageWithDigest() throws {
        let package = try HomebrewSetupPolicy.parseRelease(releaseData())
        XCTAssertEqual(package.tag, "7.0.9")
        XCTAssertEqual(package.url.absoluteString, "https://github.com/Homebrew/brew/releases/download/7.0.9/Homebrew.pkg")
        XCTAssertEqual(package.sha256, String(repeating: "a", count: 64))
        XCTAssertEqual(package.byteCount, 128)
    }
    func testReleaseRejectsOldDraftPrereleaseAndMalformedVersions() throws {
        for tag in ["7.0.3", "6.0.0", "7.0.9-beta", "../7.0.9", "7.00.9"] {
            XCTAssertThrowsError(try HomebrewSetupPolicy.parseRelease(releaseData(releaseObject(tag: tag))), tag)
        }
        for key in ["draft", "prerelease"] {
            var object = releaseObject(); object[key] = true
            XCTAssertThrowsError(try HomebrewSetupPolicy.parseRelease(releaseData(object)))
        }
    }
    func testReleaseRejectsUntrustedURLsAmbiguousAssetsAndMissingDigest() throws {
        for url in ["http://github.com/Homebrew/brew/releases/download/7.0.9/Homebrew.pkg", "https://example.com/Homebrew.pkg",
                    "https://github.com/other/brew/releases/download/7.0.9/Homebrew.pkg", "https://github.com/Homebrew/brew/releases/download/7.0.8/Homebrew.pkg",
                    "https://github.com/Homebrew/brew/releases/download/7.0.9/Homebrew.pkg?token=x"] {
            var object = releaseObject(), asset = (object["assets"] as! [[String: Any]])[0]
            asset["browser_download_url"] = url; object["assets"] = [asset]
            XCTAssertThrowsError(try HomebrewSetupPolicy.parseRelease(releaseData(object)), url)
        }
        var object = releaseObject(), asset = (object["assets"] as! [[String: Any]])[0]
        object["assets"] = [asset, asset]
        XCTAssertThrowsError(try HomebrewSetupPolicy.parseRelease(releaseData(object)))
        asset.removeValue(forKey: "digest"); object["assets"] = [asset]
        XCTAssertThrowsError(try HomebrewSetupPolicy.parseRelease(releaseData(object)))
    }
    func testReleaseBoundsMetadataAndPackageSizes() throws {
        for size: Int64 in [0, -1, 256 * 1024 * 1024 + 1] {
            XCTAssertThrowsError(try HomebrewSetupPolicy.parseRelease(releaseData(releaseObject(size: size))))
        }
        XCTAssertThrowsError(try HomebrewSetupPolicy.parseRelease(Data(repeating: 32, count: 2 * 1024 * 1024 + 1)))
        for digest in ["", "sha256:bad", "sha1:" + String(repeating: "a", count: 64), "sha256:" + String(repeating: "g", count: 64)] {
            XCTAssertThrowsError(try HomebrewSetupPolicy.parseRelease(releaseData(releaseObject(digest: digest))))
        }
    }
    func testRedirectsRequireHTTPSKnownHostsNoCredentialsAndAtMostFiveHops() {
        for value in ["https://release-assets.githubusercontent.com/blob?signature=x", "https://objects.githubusercontent.com/blob"] {
            XCTAssertTrue(HomebrewSetupPolicy.acceptsRedirect(URL(string: value)!, count: 5))
        }
        for value in ["http://github.com/file", "https://github.com.evil.test/file", "https://evil.test/file", "https://user:pass@github.com/file", "https://github.com:444/file"] {
            XCTAssertFalse(HomebrewSetupPolicy.acceptsRedirect(URL(string: value)!, count: 1), value)
        }
        XCTAssertFalse(HomebrewSetupPolicy.acceptsRedirect(URL(string: "https://github.com/file")!, count: 6))
    }
    func testMissingAndRejectedExecutablesAreNeverExecuted() async throws {
        let path = try executable("exit 0", permissions: 0o777)
        let missing = HomebrewAvailabilityChecker(discover: { nil }, candidates: { [] }, runVersion: { _ in XCTFail("Missing executable must not run"); throw URLError(.unknown) })
        let missingResult = await missing.check(); XCTAssertEqual(missingResult, .missing)
        let rejected = HomebrewAvailabilityChecker(discover: { nil }, candidates: { [path] }, runVersion: { _ in XCTFail("Rejected executable must not run"); throw URLError(.unknown) })
        guard case .unusable(let url, _) = await rejected.check() else { return XCTFail("Existing unsafe executable is not absence") }
        XCTAssertEqual(url, path)
    }
    func testAvailabilityReadsVersionFromARealIsolatedExecutable() async throws {
        let path = try executable("printf 'Homebrew 7.0.9\\n'")
        let checker = HomebrewAvailabilityChecker(discover: { HomebrewProvider.discover(path: "", configured: path.path) }, candidates: { [path] })
        let result = await checker.check(); XCTAssertEqual(result, .ready(executable: path, version: "7.0.9"))
    }
    func testAvailabilityRejectsFailedAndNonHomebrewVersionResponses() async throws {
        for body in ["printf 'Homebrew 7.0.9\\n'; exit 1", "printf 'other executable\\n'"] {
            let path = try executable(body)
            let checker = HomebrewAvailabilityChecker(discover: { path }, candidates: { [path] })
            guard case .unusable = await checker.check() else { return XCTFail("Invalid version probe cannot enable Homebrew") }
        }
        let path = root.appendingPathComponent("brew")
        let checker = HomebrewAvailabilityChecker(discover: { path }, candidates: { [path] }, runVersion: { _ in throw URLError(.timedOut) })
        guard case .unusable = await checker.check() else { return XCTFail("Timeout cannot enable Homebrew") }
    }
}
