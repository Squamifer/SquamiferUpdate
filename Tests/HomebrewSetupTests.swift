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
        return HomebrewPackageService(cacheRoot: root.appendingPathComponent("cache"), configuration: config, limits: limits, installerIsRunning: { false }, validateSystem: validate)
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
    func testSystemTrustPolicyRequiresIndependentTrustAndNormalEnabledAssessment() throws {
        func result(_ value: String, code: Int32 = 0) -> CommandResult { CommandResult(stdout: Data(value.utf8), stderr: Data(), exitStatus: code) }
        let signature = result("Status: signed by a certificate trusted by macOS\nNotarization: trusted by the Apple notary service\nCertificate Chain:\n 1. Developer ID Installer: Homebrew (ABCDEFGHIJ)\n 2. Developer ID Certification Authority\n 3. Apple Root CA\n")
        let accepted = result("/fixture/Homebrew.pkg: accepted\nsource=Notarized Developer ID\norigin=Developer ID Installer: Homebrew (ABCDEFGHIJ)\n")
        XCTAssertNoThrow(try HomebrewPackageService.validateTrust(signature: signature, assessment: accepted, status: result("assessments enabled\n")))
        for output in ["accepted\nsource=local override", "/fixture: accepted\nsource=Developer ID", "/fixture: accepted\nsource=Notarized Developer ID\norigin=other", "", "assessments disabled"] {
            XCTAssertThrowsError(try HomebrewPackageService.validateTrust(signature: signature, assessment: result(output), status: result("assessments enabled\n")))
        }
        XCTAssertNoThrow(try HomebrewPackageService.validateTrust(signature: signature, assessment: accepted, status: result("assessments disabled\n")))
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

private actor HomebrewTestChecker: HomebrewAvailabilityChecking {
    var result: HomebrewAvailability = .missing
    var checks = 0
    var held: CheckedContinuation<HomebrewAvailability, Never>?
    var shouldHold = false
    var onCheck: (@Sendable () -> Void)?
    func configure(_ result: HomebrewAvailability, hold: Bool = false, onCheck: (@Sendable () -> Void)? = nil) {
        self.result = result; shouldHold = hold; self.onCheck = onCheck
    }
    func check() async -> HomebrewAvailability {
        checks += 1
        if shouldHold { return await withCheckedContinuation { held = $0; onCheck?() } }
        onCheck?(); return result
    }
    func finish() { held?.resume(returning: result); held = nil; shouldHold = false }
}
private actor HomebrewTestPackages: HomebrewPackagePreparing {
    var requests: [CheckedContinuation<PreparedHomebrewPackage, Error>] = []
    var progress: [@Sendable (HomebrewPackageProgress) -> Void] = []
    var preparations = 0
    var validations = 0
    var discards = 0
    var rejectValidation = false
    let started: @Sendable (Int) -> Void
    let discarded: @Sendable (Int) -> Void
    init(started: @escaping @Sendable (Int) -> Void = { _ in }, discarded: @escaping @Sendable (Int) -> Void = { _ in }) { self.started = started; self.discarded = discarded }
    func prepare(progress: @escaping @Sendable (HomebrewPackageProgress) -> Void) async throws -> PreparedHomebrewPackage {
        self.progress.append(progress); preparations += 1
        // Deliberately ignores cancellation to prove that stale responses cannot open Installer.
        return try await withCheckedThrowingContinuation { requests.append($0); started(preparations) }
    }
    func finishSuccessfully() {
        guard !requests.isEmpty else { return }
        requests.removeFirst().resume(returning: PreparedHomebrewPackage(fileURL: URL(fileURLWithPath: "/fixture/Homebrew.pkg"), release: HomebrewPackage(tag: "7.0.9", url: HomebrewSetupPolicy.endpoint, byteCount: 10, sha256: "fixture")))
    }
    func emit(_ event: HomebrewPackageProgress, request: Int = 0) { progress[request](event) }
    func validateForOpening(_ package: PreparedHomebrewPackage) throws { validations += 1; if rejectValidation { throw HomebrewSetupError.invalidPackage } }
    func discard(_ package: PreparedHomebrewPackage) { discards += 1; discarded(discards) }
}

extension HomebrewSetupTests {
    @MainActor func isolatedDefaults() -> (UserDefaults, String) {
        let name = "fr.squamifer.homebrew.tests." + UUID().uuidString
        return (UserDefaults(suiteName: name)!, name)
    }
    @MainActor func testControllerSingleAttemptCancellationAndLateResponse() async throws {
        let (defaults, name) = isolatedDefaults(); defer { defaults.removePersistentDomain(forName: name) }
        let started = expectation(description: "Single preparation"), discarded = expectation(description: "Cancelled result discarded")
        let packages = HomebrewTestPackages(started: { _ in started.fulfill() }, discarded: { _ in discarded.fulfill() })
        var opens = 0, refreshes = 0
        let controller = HomebrewSetupController(checker: HomebrewTestChecker(), packages: packages, defaults: defaults, openInstaller: { _ in opens += 1 }, becameAvailable: { refreshes += 1 })
        controller.install(); controller.install()
        await fulfillment(of: [started], timeout: 3)
        let preparations = await packages.preparations; XCTAssertEqual(preparations, 1)
        controller.cancel(); await packages.finishSuccessfully()
        await fulfillment(of: [discarded], timeout: 3)
        XCTAssertEqual(opens, 0); XCTAssertEqual(refreshes, 0); XCTAssertEqual(controller.state, .missing)
    }
    @MainActor func testOldResponseCannotAffectReplacementAttempt() async throws {
        let (defaults, name) = isolatedDefaults(); defer { defaults.removePersistentDomain(forName: name) }
        let first = expectation(description: "First request"), second = expectation(description: "Second request"), discarded = expectation(description: "Old package discarded")
        let secondDiscarded = expectation(description: "Replacement cancelled result discarded")
        let packages = HomebrewTestPackages(started: { count in if count == 1 { first.fulfill() } else { second.fulfill() } }, discarded: { count in if count == 1 { discarded.fulfill() } else { secondDiscarded.fulfill() } })
        var opens = 0
        let controller = HomebrewSetupController(checker: HomebrewTestChecker(), packages: packages, defaults: defaults, openInstaller: { _ in opens += 1 }, becameAvailable: {})
        controller.install(); await fulfillment(of: [first], timeout: 3)
        controller.cancel(); controller.install(); await fulfillment(of: [second], timeout: 3)
        await packages.emit(.downloading(received: 999, total: 1000))
        await packages.finishSuccessfully(); await fulfillment(of: [discarded], timeout: 3)
        XCTAssertEqual(controller.state, .preparing); XCTAssertEqual(opens, 0)
        controller.cancel(); await packages.finishSuccessfully()
        await fulfillment(of: [secondDiscarded], timeout: 3)
    }
    @MainActor func testExternalInstallationCancelsPreparationAndRefreshesOnlyOnce() async throws {
        let (defaults, name) = isolatedDefaults(); defer { defaults.removePersistentDomain(forName: name) }
        let started = expectation(description: "Preparation started"), discarded = expectation(description: "Unneeded result discarded")
        let packages = HomebrewTestPackages(started: { _ in started.fulfill() }, discarded: { _ in discarded.fulfill() })
        let checker = HomebrewTestChecker(); var opens = 0, refreshes = 0
        let controller = HomebrewSetupController(checker: checker, packages: packages, defaults: defaults, openInstaller: { _ in opens += 1 }, becameAvailable: { refreshes += 1 })
        controller.setSuggestionHidden(true)
        controller.install(); await fulfillment(of: [started], timeout: 3)
        let brew = URL(fileURLWithPath: "/opt/homebrew/bin/brew")
        await checker.configure(.ready(executable: brew, version: "7.0.9"))
        await controller.refreshAvailability(); await controller.refreshAvailability()
        await packages.finishSuccessfully(); await fulfillment(of: [discarded], timeout: 3)
        XCTAssertEqual(controller.state, .available(executable: brew, version: "7.0.9"))
        XCTAssertEqual(opens, 0); XCTAssertEqual(refreshes, 1); XCTAssertTrue(controller.suggestionHidden)
    }
    @MainActor func testControllerCoalescesAvailabilityChecks() async throws {
        let (defaults, name) = isolatedDefaults(); defer { defaults.removePersistentDomain(forName: name) }
        let started = expectation(description: "Shared availability check")
        let checker = HomebrewTestChecker(); await checker.configure(.missing, hold: true, onCheck: { started.fulfill() })
        let controller = HomebrewSetupController(checker: checker, packages: HomebrewTestPackages(), defaults: defaults, openInstaller: { _ in XCTFail() }, becameAvailable: {})
        let first = Task { await controller.refreshAvailability() }, second = Task { await controller.refreshAvailability() }
        await fulfillment(of: [started], timeout: 3)
        let count = await checker.checks; XCTAssertEqual(count, 1)
        await checker.finish(); await first.value; await second.value
        XCTAssertEqual(controller.state, .missing)
    }
    @MainActor func testInstallerHandoffIsNotSuccessAndCannotBeCancelled() async throws {
        let (defaults, name) = isolatedDefaults(); defer { defaults.removePersistentDomain(forName: name) }
        let started = expectation(description: "Preparation"), opened = expectation(description: "Installer handoff")
        let packages = HomebrewTestPackages(started: { _ in started.fulfill() })
        var refreshes = 0
        let controller = HomebrewSetupController(checker: HomebrewTestChecker(), packages: packages, defaults: defaults, openInstaller: { _ in opened.fulfill() }, becameAvailable: { refreshes += 1 })
        controller.install(); await fulfillment(of: [started], timeout: 3)
        await packages.finishSuccessfully(); await fulfillment(of: [opened], timeout: 3)
        XCTAssertEqual(controller.state, .awaitingInstaller); XCTAssertFalse(controller.canCancel)
        controller.cancel(); await controller.refreshAvailability()
        XCTAssertEqual(controller.state, .awaitingInstaller); XCTAssertEqual(refreshes, 0)
        let validations = await packages.validations; XCTAssertEqual(validations, 1)
        let discards = await packages.discards; XCTAssertEqual(discards, 0)
    }
    @MainActor func testControllerRefusesUnusableHomebrewWithoutReinstallation() async throws {
        let (defaults, name) = isolatedDefaults(); defer { defaults.removePersistentDomain(forName: name) }
        let checker = HomebrewTestChecker(); await checker.configure(.unusable(executable: root, reason: "Probe failed"))
        let packages = HomebrewTestPackages()
        let controller = HomebrewSetupController(checker: checker, packages: packages, defaults: defaults, openInstaller: { _ in XCTFail() }, becameAvailable: {})
        await controller.refreshAvailability(); controller.install()
        XCTAssertFalse(controller.canInstall)
        guard case .failed = controller.state else { return XCTFail("An unusable installation needs its own error") }
        let count = await packages.preparations; XCTAssertEqual(count, 0)
    }
    @MainActor func testOpenFailureDiscardsPackageAndOffersRetry() async throws {
        let (defaults, name) = isolatedDefaults(); defer { defaults.removePersistentDomain(forName: name) }
        let started = expectation(description: "Preparation"), discarded = expectation(description: "Refused handoff cleaned")
        let packages = HomebrewTestPackages(started: { _ in started.fulfill() }, discarded: { _ in discarded.fulfill() })
        let controller = HomebrewSetupController(checker: HomebrewTestChecker(), packages: packages, defaults: defaults, openInstaller: { _ in throw CocoaError(.fileReadNoPermission) }, becameAvailable: {})
        controller.install(); await fulfillment(of: [started], timeout: 3)
        await packages.finishSuccessfully(); await fulfillment(of: [discarded], timeout: 3)
        guard case .failed = controller.state else { return XCTFail("Handoff failure remains visible") }
        XCTAssertTrue(controller.canInstall)
    }
    @MainActor func testHiddenSuggestionPersistsAndCanBeRestored() async throws {
        let (defaults, name) = isolatedDefaults(); defer { defaults.removePersistentDomain(forName: name) }
        func make() -> HomebrewSetupController { HomebrewSetupController(checker: HomebrewTestChecker(), packages: HomebrewTestPackages(), defaults: defaults, openInstaller: { _ in XCTFail() }, becameAvailable: {}) }
        let controller = make(); XCTAssertFalse(controller.suggestionHidden)
        controller.setSuggestionHidden(true)
        let relaunched = make(); XCTAssertTrue(relaunched.suggestionHidden)
        await relaunched.refreshAvailability(); XCTAssertEqual(relaunched.state, .missing)
        relaunched.setSuggestionHidden(false); XCTAssertFalse(defaults.bool(forKey: "HomebrewSuggestionHidden"))
    }
}

private final class HomebrewFixtureTable: NSObject, NSTableViewDataSource {
    func numberOfRows(in tableView: NSTableView) -> Int { 2 }
    func tableView(_ tableView: NSTableView, objectValueFor tableColumn: NSTableColumn?, row: Int) -> Any? { "Fixture \(row)" }
}
extension HomebrewSetupTests {
    @MainActor func control<T: NSView>(_ identifier: String, in view: NSView, as type: T.Type = T.self) throws -> T {
        if view.identifier?.rawValue == identifier, let result = view as? T { return result }
        for child in view.subviews + ((view as? NSStackView)?.detachedViews ?? []) {
            if let found: T = try? control(identifier, in: child, as: type) { return found }
        }
        throw XCTUnwrapError(identifier: identifier)
    }
    private struct XCTUnwrapError: Error { let identifier: String }
    @MainActor func testNativeRootKeepsBothPanelsAndSelectionAtMinimumAndNormalSizes() async throws {
        let (defaults, name) = isolatedDefaults(); defer { defaults.removePersistentDomain(forName: name) }
        let checker = HomebrewTestChecker()
        let setup = HomebrewSetupController(checker: checker, packages: HomebrewTestPackages(), defaults: defaults, openInstaller: { _ in XCTFail() }, becameAvailable: {})
        let table = NSTableView(), dataSource = HomebrewFixtureTable(); table.dataSource = dataSource
        table.addTableColumn(NSTableColumn(identifier: .init("fixture"))); table.reloadData(); table.selectRowIndexes(IndexSet(integer: 1), byExtendingSelection: false)
        let list = NSViewController(); list.view = table
        let detail = NSViewController(); detail.view = NSView()
        let split = NSSplitViewController()
        let left = NSSplitViewItem(sidebarWithViewController: list); left.minimumThickness = 300
        let right = NSSplitViewItem(viewController: detail); right.minimumThickness = 440
        split.addSplitViewItem(left); split.addSplitViewItem(right)
        let root = HomebrewSetupRootViewController(split: split, setup: setup)
        let window = NSWindow(contentViewController: root); defer { window.orderOut(nil) }
        await setup.refreshAvailability()
        for size in [NSSize(width: 820, height: 540), NSSize(width: 960, height: 660)] {
            window.setContentSize(size); root.view.layoutSubtreeIfNeeded(); split.splitView.setPosition(330, ofDividerAt: 0); root.view.layoutSubtreeIfNeeded()
            let banner: NSView = try control("homebrew.banner", in: root.view)
            XCTAssertFalse(banner.isHidden); XCTAssertGreaterThan(banner.frame.height, 40); XCTAssertLessThan(banner.frame.height, 140)
            let install: NSButton = try control("homebrew.install", in: root.view)
            XCTAssertTrue(install.isEnabled); XCTAssertGreaterThan(install.frame.width, 80)
            let explanation: NSTextField = try control("homebrew.banner.explanation", in: root.view)
            let needed = explanation.cell!.cellSize(forBounds: NSRect(x: 0, y: 0, width: explanation.bounds.width, height: 1000)).height
            XCTAssertGreaterThanOrEqual(explanation.bounds.height, needed, "The complete benefit explanation must be visible")
            XCTAssertGreaterThanOrEqual(split.view.frame.height, size.height - banner.frame.height - 50, "Both panels must fill the remaining window height")
            XCTAssertGreaterThanOrEqual(list.view.frame.width, 300); XCTAssertGreaterThanOrEqual(detail.view.frame.width, 440)
            XCTAssertFalse(split.view.hasAmbiguousLayout, "The divider must have a fully constrained host")
            XCTAssertTrue(root.split === split); XCTAssertTrue(split.splitViewItems[0].viewController === list); XCTAssertTrue(split.splitViewItems[1].viewController === detail)
            XCTAssertEqual(table.selectedRow, 1)
        }
        setup.setSuggestionHidden(true); root.view.layoutSubtreeIfNeeded()
        let banner: NSView = try control("homebrew.banner", in: root.view); XCTAssertTrue(banner.isHidden)
        setup.setSuggestionHidden(false); XCTAssertFalse(banner.isHidden); XCTAssertEqual(table.selectedRow, 1)
        await checker.configure(.ready(executable: URL(fileURLWithPath: "/fixture/brew"), version: "7.0.9")); await setup.refreshAvailability()
        XCTAssertTrue(banner.isHidden)
    }
    @MainActor func testSettingsRestoreSuggestionWithoutDisablingDetection() async throws {
        let (defaults, name) = isolatedDefaults(); defer { defaults.removePersistentDomain(forName: name) }
        let setup = HomebrewSetupController(checker: HomebrewTestChecker(), packages: HomebrewTestPackages(), defaults: defaults, openInstaller: { _ in XCTFail() }, becameAvailable: {})
        setup.setSuggestionHidden(true); await setup.refreshAvailability()
        let settings = HomebrewSettingsViewController(setup: setup); _ = settings.view
        let suggestion: NSButton = try control("homebrew.suggestion", in: settings.view)
        XCTAssertEqual(suggestion.state, .off); suggestion.performClick(nil)
        XCTAssertFalse(setup.suggestionHidden); XCTAssertTrue(setup.showSuggestion)
        let configure: NSButton = try control("homebrew.configure", in: settings.view); XCTAssertTrue(configure.isEnabled)
    }
    @MainActor func testProgressUsesRealBytesAndOffersCancellationOnlyBeforeHandoff() async throws {
        let (defaults, name) = isolatedDefaults(); defer { defaults.removePersistentDomain(forName: name) }
        let started = expectation(description: "Preparing"), opened = expectation(description: "Handed off")
        let packages = HomebrewTestPackages(started: { _ in started.fulfill() })
        let setup = HomebrewSetupController(checker: HomebrewTestChecker(), packages: packages, defaults: defaults, openInstaller: { _ in opened.fulfill() }, becameAvailable: {})
        let sheet = HomebrewSetupViewController(setup: setup); _ = sheet.view
        setup.install(); await fulfillment(of: [started], timeout: 3)
        let progress: NSProgressIndicator = try control("homebrew.progress", in: sheet.view)
        let cancel: NSButton = try control("homebrew.cancel", in: sheet.view)
        XCTAssertTrue(progress.isIndeterminate); XCTAssertFalse(cancel.isHidden)
        let changed = expectation(forNotification: HomebrewSetupController.didChange, object: setup) { _ in setup.state == .downloading(received: 25, total: 100) }
        await packages.emit(.downloading(received: 25, total: 100)); await fulfillment(of: [changed], timeout: 3)
        XCTAssertFalse(progress.isIndeterminate); XCTAssertEqual(progress.doubleValue, 25); XCTAssertEqual(progress.maxValue, 100)
        let modes = HomebrewProgressModes()
        let observation = progress.observe(\.isIndeterminate, options: [.new]) { indicator, _ in modes.record(indicator.isIndeterminate) }
        defer { observation.invalidate() }
        let advanced = expectation(forNotification: HomebrewSetupController.didChange, object: setup) { _ in setup.state == .downloading(received: 50, total: 100) }
        await packages.emit(.downloading(received: 50, total: 100)); await fulfillment(of: [advanced], timeout: 3)
        XCTAssertFalse(modes.values.contains(true), "A byte update must not restart indeterminate animation")
        let large = expectation(forNotification: HomebrewSetupController.didChange, object: setup) { _ in setup.state == .downloading(received: 25_000_000, total: 100_000_000) }
        await packages.emit(.downloading(received: 25_000_000, total: 100_000_000)); await fulfillment(of: [large], timeout: 3)
        XCTAssertEqual(progress.maxValue, 100, "Use the native percentage range for large packages")
        XCTAssertEqual(progress.doubleValue, 25)
        await packages.finishSuccessfully(); await fulfillment(of: [opened], timeout: 3)
        XCTAssertTrue(cancel.isHidden); XCTAssertTrue(progress.isHidden)
        let primary: NSButton = try control("homebrew.primary", in: sheet.view); XCTAssertFalse(primary.isHidden)
    }
}

extension HomebrewSetupTests {
    func testMacOS27SignatureFormatSupportsDisabledGatekeeperWithIndependentTrust() throws {
        func result(_ text: String) -> CommandResult { CommandResult(stdout: Data(text.utf8), stderr: Data(), exitStatus: 0) }
        let signature = result("Status: signed by a developer certificate issued by Apple for distribution\nNotarization: trusted by the Apple notary service\nCertificate Chain:\n1. Developer ID Installer: Patrick Linnane (927JGANW46)\n2. Developer ID Certification Authority\n3. Apple Root CA\n")
        let assessment = result("/fixture/Homebrew.pkg: accepted\nsource=Notarized Developer ID\norigin=Developer ID Installer: Patrick Linnane (927JGANW46)\n")
        XCTAssertNoThrow(try HomebrewPackageService.validateTrust(signature: signature, assessment: assessment, status: result("assessments enabled\n")))
        let disabled = CommandResult(stdout: Data("assessments disabled\n".utf8), stderr: Data(), exitStatus: 1)
        let override = result("/fixture: accepted\nsource=Notarized Developer ID\noverride=security disabled\n")
        XCTAssertNoThrow(try HomebrewPackageService.validateTrust(signature: signature, assessment: override, status: disabled))
        XCTAssertNoThrow(try HomebrewPackageService.validateTrust(signature: signature, assessment: nil, status: disabled))
        XCTAssertThrowsError(try HomebrewPackageService.validateTrust(signature: signature, assessment: nil, status: result("assessments enabled\n")))
        XCTAssertThrowsError(try HomebrewPackageService.validateTrust(signature: signature, assessment: override, status: result("assessments enabled\n")))
        for invalid in ["unsigned", "Status: revoked signature", String(decoding: signature.stdout, as: UTF8.self).replacingOccurrences(of: "Notarization: trusted by the Apple notary service", with: "Notarization: unknown")] {
            XCTAssertThrowsError(try HomebrewPackageService.validateTrust(signature: result(invalid), assessment: override, status: disabled))
        }
        XCTAssertThrowsError(try HomebrewPackageService.validateTrust(signature: signature, assessment: override, status: result("unknown policy")))
        XCTAssertThrowsError(try HomebrewPackageService.validateTrust(signature: signature, assessment: nil, status: CommandResult(stdout: disabled.stdout, stderr: Data(), exitStatus: 2)))
    }
}

private final class HomebrewProgressModes: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [Bool] = []
    var values: [Bool] { lock.withLock { storage } }
    func record(_ value: Bool) { lock.withLock { storage.append(value) } }
}
