// Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
import AppKit
import CryptoKit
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

// The fixture exercises URLSession's real delegate delivery; no external network or installer.
private final class HomebrewURLProtocol: URLProtocol, @unchecked Sendable {
    static let lock = NSLock()
    static var handler: ((HomebrewURLProtocol) -> Void)?
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() { Self.lock.withLock { Self.handler }?(self) }
    override func stopLoading() {}
    func respond(_ data: Data, status: Int = 200, length: Int? = nil) {
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1", headerFields: ["Content-Length": String(length ?? data.count)])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        for offset in stride(from: 0, to: data.count, by: 7) { client?.urlProtocol(self, didLoad: data.subdata(in: offset..<min(offset + 7, data.count))) }
        client?.urlProtocolDidFinishLoading(self)
    }
}
private final class HomebrewTestLog: @unchecked Sendable {
    let lock = NSLock()
    var events: [HomebrewPackageProgress] = []
    var validations = 0
    func append(_ event: HomebrewPackageProgress) { lock.withLock { events.append(event) } }
    func validate() { lock.withLock { validations += 1 } }
}

extension HomebrewSetupTests {
    var fixtureBytes: Data { Data("official-package-fixture-not-executable".utf8) }
    func packageMetadata(bytes: Data? = nil, declared: Int? = nil, digest: String? = nil) throws -> Data {
        let bytes = bytes ?? fixtureBytes
        return try releaseData(releaseObject(size: Int64(declared ?? bytes.count), digest: digest ?? "sha256:" + SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()))
    }
    func service(metadata: Data? = nil, bytes: Data? = nil, length: Int? = nil, status: Int = 200,
                 limits: HomebrewTransferLimits = HomebrewTransferLimits(),
                 held: XCTestExpectation? = nil,
                 validate: @escaping @Sendable (URL) async throws -> Void = { _ in }) throws -> HomebrewPackageService {
        let metadata = try metadata ?? packageMetadata(), bytes = bytes ?? fixtureBytes
        HomebrewURLProtocol.lock.withLock {
            HomebrewURLProtocol.handler = { request in
                if request.request.url == HomebrewSetupPolicy.endpoint { request.respond(metadata) }
                else if let held { held.fulfill() }
                else { request.respond(bytes, status: status, length: length) }
            }
        }
        let config = URLSessionConfiguration.ephemeral; config.protocolClasses = [HomebrewURLProtocol.self]
        return HomebrewPackageService(cacheRoot: root.appendingPathComponent("cache"), configuration: config, limits: limits, validateSystem: validate)
    }
    func assertThrows(_ operation: () async throws -> Void, file: StaticString = #filePath, line: UInt = #line) async {
        do { try await operation(); XCTFail("Expected refusal", file: file, line: line) } catch {}
    }
    func replaceWithDifferentFixture(_ url: URL) throws { try Data(repeating: 42, count: fixtureBytes.count).write(to: url) }
    func testPackageStreamsToPrivateFileAndRevalidates() async throws {
        let log = HomebrewTestLog()
        let service = try service(validate: { _ in log.validate() })
        let prepared = try await service.prepare(progress: { log.append($0) })
        XCTAssertEqual(try Data(contentsOf: prepared.fileURL), fixtureBytes)
        XCTAssertEqual((try FileManager.default.attributesOfItem(atPath: prepared.fileURL.path)[.posixPermissions] as? NSNumber)?.intValue, 0o600)
        XCTAssertEqual((try FileManager.default.attributesOfItem(atPath: prepared.fileURL.deletingLastPathComponent().path)[.posixPermissions] as? NSNumber)?.intValue, 0o700)
        XCTAssertTrue(log.events.contains(.downloading(received: Int64(fixtureBytes.count), total: Int64(fixtureBytes.count))))
        XCTAssertEqual(log.events.last, .verifying)
        try await service.validateForOpening(prepared)
        XCTAssertEqual(log.validations, 2)
        await service.discard(prepared)
        XCTAssertFalse(FileManager.default.fileExists(atPath: prepared.fileURL.path))
    }
    func testPackageRejectsDigestTruncationHTTPAndSizeOverflowAndCleans() async throws {
        let cases: [(Data?, Data?, Int?, Int, HomebrewTransferLimits)] = [
            (try packageMetadata(digest: "sha256:" + String(repeating: "0", count: 64)), nil, nil, 200, .init()),
            (nil, Data(fixtureBytes.dropLast()), fixtureBytes.count, 200, .init()),
            (nil, nil, nil, 503, .init()),
            (nil, nil, nil, 200, .init(package: 10)),
            (nil, nil, nil, 200, .init(metadata: 10))
        ]
        for (metadata, bytes, length, status, limits) in cases {
            let service = try service(metadata: metadata, bytes: bytes, length: length, status: status, limits: limits)
            await assertThrows { _ = try await service.prepare(progress: { _ in }) }
            XCTAssertEqual((try? FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent("cache").path)) ?? [], [])
        }
    }
    func testCancellationStopsHeldTransferAndRemovesItsDirectory() async throws {
        let held = expectation(description: "Package request started")
        let service = try service(held: held)
        let work = Task { try await service.prepare(progress: { _ in }) }
        await fulfillment(of: [held], timeout: 3)
        work.cancel()
        await assertThrows { _ = try await work.value }
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent("cache").path), [])
    }
    func testRevalidationRejectsReplacementSymlinkAndForeignPath() async throws {
        let service = try service()
        let prepared = try await service.prepare(progress: { _ in })
        try replaceWithDifferentFixture(prepared.fileURL)
        await assertThrows { try await service.validateForOpening(prepared) }
        let outside = root.appendingPathComponent("outside.pkg"); try fixtureBytes.write(to: outside)
        try FileManager.default.removeItem(at: prepared.fileURL)
        try FileManager.default.createSymbolicLink(at: prepared.fileURL, withDestinationURL: outside)
        await assertThrows { try await service.validateForOpening(prepared) }
        let foreign = PreparedHomebrewPackage(fileURL: outside, release: prepared.release)
        await assertThrows { try await service.validateForOpening(foreign) }
        await service.discard(foreign)
        XCTAssertTrue(FileManager.default.fileExists(atPath: outside.path))
    }
    func testSystemValidationFailureNeverReturnsPreparedPackage() async throws {
        let service = try service(validate: { _ in throw HomebrewSetupError.untrustedPackage })
        await assertThrows { _ = try await service.prepare(progress: { _ in }) }
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent("cache").path), [])
    }
    func testSystemTrustPolicyRejectsOverridesDisabledAssessmentAndUnknownOutput() throws {
        func result(_ value: String, code: Int32 = 0) -> CommandResult { CommandResult(stdout: Data(value.utf8), stderr: Data(), exitStatus: code) }
        let signature = result("Status: signed by a certificate trusted by macOS\nCertificate Chain:\n 1. Developer ID Installer: Homebrew (ABCDEFGHIJ)\n 2. Developer ID Certification Authority\n 3. Apple Root CA\n")
        let accepted = result("/fixture/Homebrew.pkg: accepted\nsource=Notarized Developer ID\norigin=Developer ID Installer: Homebrew (ABCDEFGHIJ)\n")
        XCTAssertNoThrow(try HomebrewPackageService.validateTrust(signature: signature, assessment: accepted, status: result("assessments enabled\n")))
        for output in ["accepted\nsource=local override", "/fixture: accepted\nsource=Developer ID", "/fixture: accepted\nsource=Notarized Developer ID\norigin=other", "", "assessments disabled"] {
            XCTAssertThrowsError(try HomebrewPackageService.validateTrust(signature: signature, assessment: result(output), status: result("assessments enabled\n")))
        }
        XCTAssertThrowsError(try HomebrewPackageService.validateTrust(signature: signature, assessment: accepted, status: result("assessments disabled\n")))
        XCTAssertThrowsError(try HomebrewPackageService.validateTrust(signature: result("unsigned"), assessment: accepted, status: result("assessments enabled\n")))
        XCTAssertThrowsError(try HomebrewPackageService.validateTrust(signature: signature, assessment: result("accepted", code: 1), status: result("assessments enabled\n")))
    }
    func testCacheCleanupPreservesRecentForeignSymlinkAndInstallerInUse() async throws {
        let service = try service()
        let old = try await service.prepare(progress: { _ in })
        let directory = old.fileURL.deletingLastPathComponent()
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -8 * 86400)], ofItemAtPath: directory.path)
        let cache = directory.deletingLastPathComponent()
        let activeInstaller = HomebrewPackageService(cacheRoot: cache, installerIsRunning: { true })
        try await activeInstaller.cleanup()
        XCTAssertTrue(FileManager.default.fileExists(atPath: old.fileURL.path))
        let recent = try await service.prepare(progress: { _ in })
        let outside = root.appendingPathComponent("outside"); try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: false)
        let link = cache.appendingPathComponent(UUID().uuidString); try FileManager.default.createSymbolicLink(at: link, withDestinationURL: outside)
        let foreign = cache.appendingPathComponent("foreign"); try FileManager.default.createDirectory(at: foreign, withIntermediateDirectories: false)
        try await service.cleanup()
        XCTAssertFalse(FileManager.default.fileExists(atPath: old.fileURL.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: recent.fileURL.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: outside.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: foreign.path))
        XCTAssertNotNil(try? FileManager.default.attributesOfItem(atPath: link.path))
    }
    func testCacheCleanupNeverRemovesAnActiveTransferEvenIfOld() async throws {
        let held = expectation(description: "Active package transfer")
        let service = try service(held: held)
        let work = Task { try await service.prepare(progress: { _ in }) }
        await fulfillment(of: [held], timeout: 3)
        let cache = root.appendingPathComponent("cache")
        let directory = try XCTUnwrap(FileManager.default.contentsOfDirectory(at: cache, includingPropertiesForKeys: nil).first)
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -8 * 86400)], ofItemAtPath: directory.path)
        try await service.cleanup()
        XCTAssertTrue(FileManager.default.fileExists(atPath: directory.path))
        work.cancel()
        await assertThrows { _ = try await work.value }
    }
    func testTransferRejectsUntrustedRedirectBeforeAnyBody() async throws {
        let service = try service()
        HomebrewURLProtocol.lock.withLock {
            HomebrewURLProtocol.handler = { request in
                let response = HTTPURLResponse(url: request.request.url!, statusCode: 302, httpVersion: nil, headerFields: ["Location": "https://evil.test/package"])!
                request.client?.urlProtocol(request, wasRedirectedTo: URLRequest(url: URL(string: "https://evil.test/package")!), redirectResponse: response)
            }
        }
        await assertThrows { _ = try await service.prepare(progress: { _ in }) }
    }
}
