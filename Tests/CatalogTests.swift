// Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
import XCTest
@testable import SquamiferUpdate

/// Homebrew catalog loading, exercised with a local stand-in for the server and a disposable cache.
final class CatalogTests: XCTestCase {
    private typealias Reply = (data: Data?, response: URLResponse?, error: Error?)
    private final class Server: @unchecked Sendable {
        private let lock = NSLock()
        private var received: [URLRequest] = []
        private var answer: (URLRequest) -> Reply
        init(_ answer: @escaping (URLRequest) -> Reply) { self.answer = answer }
        var requests: [URLRequest] { lock.withLock { received } }
        func respond(_ answer: @escaping (URLRequest) -> Reply) { lock.withLock { self.answer = answer } }
        func fetch(_ request: URLRequest, completion: @escaping @Sendable (Data?, URLResponse?, Error?) -> Void) {
            let reply = lock.withLock { received.append(request); return answer(request) }
            completion(reply.data, reply.response, reply.error)
        }
    }

    private var root: URL!
    private var cache: URL { root.appendingPathComponent("Cache") }
    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("Squamifer-catalog-test-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }
    override func tearDownWithError() throws { try FileManager.default.removeItem(at: root) }

    private func catalog(version: String = "2.0", padding: Int = 0) -> Data {
        let json = #"[{"token":"fixture","version":"\#(version)","depends_on":{"macos":{">=":["15.4"]}},"artifacts":[{"app":["Fixture.app"]},{"uninstall":[{"quit":"fr.fixture.app"}]}]}]"#
        return Data(json.utf8) + Data(repeating: UInt8(ascii: " "), count: padding)
    }
    private func reply(_ data: Data?, status: Int = 200, etag: String? = nil) -> Reply {
        (data, HTTPURLResponse(url: UpdateRepository.catalogURL, statusCode: status, httpVersion: "HTTP/2", headerFields: etag.map { ["ETag": $0] }), nil)
    }
    private func app() throws -> App.Bundle {
        let url = root.appendingPathComponent("Fixture.app")
        try FileManager.default.createDirectory(at: url.appendingPathComponent("Contents"), withIntermediateDirectories: true)
        let plist = ["CFBundleName": "Fixture", "CFBundleIdentifier": "fr.fixture.app", "CFBundlePackageType": "APPL", "CFBundleShortVersionString": "1.0", "CFBundleVersion": "10"]
        try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0).write(to: url.appendingPathComponent("Contents/Info.plist"))
        return try XCTUnwrap(BundleCollector.bundle(forAppAt: url))
    }
    /// Every check batch creates its own repository, so each lookup does the same here.
    private func lookup(_ server: Server, exclusions: Set<String> = []) throws -> Result<UpdateRepository.Entry?, Error> {
        let repository = UpdateRepository(cacheDirectory: cache, exclusions: exclusions, fetch: server.fetch)
        let done = expectation(description: "Catalog lookup")
        nonisolated(unsafe) var result: Result<UpdateRepository.Entry?, Error>?
        repository.updateInfo(for: try app()) { result = $0; done.fulfill() }
        wait(for: [done], timeout: 20)
        return try XCTUnwrap(result)
    }
    private func age(_ interval: TimeInterval) throws {
        for file in try FileManager.default.contentsOfDirectory(at: cache, includingPropertiesForKeys: nil) {
            try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(-interval)], ofItemAtPath: file.path)
        }
    }

    // MARK: - Size limit

    func testCatalogLargerThanTwentyMegabytesIsAccepted() throws {
        // The live catalog reached 20,056,283 bytes on 2026-12-28 and was rejected as a whole.
        let server = Server { _ in self.reply(self.catalog(padding: 20_056_283)) }
        XCTAssertEqual(try lookup(server).get()?.version.versionNumber, "2.0")
    }
    func testCatalogStillHasAnUpperBound() throws {
        let server = Server { _ in self.reply(self.catalog(padding: 64_000_001)) }
        XCTAssertThrowsError(try lookup(server).get())
    }
    func testOtherResponsesKeepTheDefaultLimit() {
        XCTAssertThrowsError(try NetworkPolicy.validate(data: Data(count: 20_000_001), response: reply(nil).response, error: nil))
    }

    // MARK: - Reuse

    func testFreshCacheAvoidsTheNetwork() throws {
        let server = Server { _ in self.reply(self.catalog(), etag: "\"a\"") }
        let first = try XCTUnwrap(lookup(server).get()); let second = try XCTUnwrap(lookup(server).get())
        XCTAssertEqual(server.requests.count, 1)
        XCTAssertEqual(second.token, first.token)
        XCTAssertEqual(second.version, first.version)
        XCTAssertEqual(second.names, first.names)
        XCTAssertEqual(second.bundleIdentifiers, first.bundleIdentifiers)
        XCTAssertEqual(second.minimumOSVersion?.majorVersion, 15); XCTAssertEqual(second.minimumOSVersion?.minorVersion, 4)
    }
    func testCacheKeepsOnlyWhatMatchingNeeds() throws {
        _ = try lookup(Server { _ in self.reply(self.catalog(padding: 5_000_000)) }).get()
        let files = try FileManager.default.contentsOfDirectory(at: cache, includingPropertiesForKeys: [.fileSizeKey])
        XCTAssertEqual(files.count, 1)
        XCTAssertLessThan(try XCTUnwrap(files.first?.resourceValues(forKeys: [.fileSizeKey]).fileSize), 2_000)
    }
    func testExpiredCacheIsRevalidatedWithoutDownloadingAgain() throws {
        let server = Server { _ in self.reply(self.catalog(), etag: "W/\"a\"") }
        _ = try lookup(server).get()
        XCTAssertNil(server.requests[0].value(forHTTPHeaderField: "If-None-Match"))
        try age(3_700)
        server.respond { _ in self.reply(nil, status: 304) }
        XCTAssertEqual(try lookup(server).get()?.version.versionNumber, "2.0")
        XCTAssertEqual(server.requests.count, 2)
        XCTAssertEqual(server.requests[1].value(forHTTPHeaderField: "If-None-Match"), "W/\"a\"")
        // The confirmation counts as a check: the next batch stays local.
        XCTAssertEqual(try lookup(server).get()?.version.versionNumber, "2.0")
        XCTAssertEqual(server.requests.count, 2)
    }
    func testChangedCatalogReplacesTheCache() throws {
        let server = Server { _ in self.reply(self.catalog(), etag: "\"a\"") }
        _ = try lookup(server).get(); try age(3_700)
        server.respond { _ in self.reply(self.catalog(version: "3.0"), etag: "\"b\"") }
        XCTAssertEqual(try lookup(server).get()?.version.versionNumber, "3.0")
        try age(3_700)
        server.respond { _ in self.reply(nil, status: 304) }
        XCTAssertEqual(try lookup(server).get()?.version.versionNumber, "3.0")
        XCTAssertEqual(server.requests.last?.value(forHTTPHeaderField: "If-None-Match"), "\"b\"")
    }
    func testCacheFromTheFutureIsNotTrustedAsFresh() throws {
        let server = Server { _ in self.reply(self.catalog(), etag: "\"a\"") }
        _ = try lookup(server).get(); try age(-86_400)
        _ = try lookup(server).get()
        XCTAssertEqual(server.requests.count, 2)
    }

    // MARK: - Failures

    func testUnreadableCacheFallsBackToAFullDownload() throws {
        let server = Server { _ in self.reply(self.catalog(), etag: "\"a\"") }
        _ = try lookup(server).get()
        for file in try FileManager.default.contentsOfDirectory(at: cache, includingPropertiesForKeys: nil) { try Data("{".utf8).write(to: file) }
        XCTAssertEqual(try lookup(server).get()?.version.versionNumber, "2.0")
        XCTAssertNil(try XCTUnwrap(server.requests.last).value(forHTTPHeaderField: "If-None-Match"))
    }
    func testCacheFromAnotherFormatIsIgnored() throws {
        let server = Server { _ in self.reply(self.catalog(), etag: "\"a\"") }
        _ = try lookup(server).get()
        for file in try FileManager.default.contentsOfDirectory(at: cache, includingPropertiesForKeys: nil) {
            var stored = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
            stored["format"] = 0
            try JSONSerialization.data(withJSONObject: stored).write(to: file)
        }
        _ = try lookup(server).get()
        XCTAssertEqual(server.requests.count, 2)
        XCTAssertNil(server.requests[1].value(forHTTPHeaderField: "If-None-Match"))
    }
    func testNotModifiedWithoutACacheIsAnError() throws {
        XCTAssertThrowsError(try lookup(Server { _ in self.reply(nil, status: 304) }).get())
    }
    func testNetworkFailureIsReportedInsteadOfServingAnExpiredCache() throws {
        let server = Server { _ in self.reply(self.catalog(), etag: "\"a\"") }
        _ = try lookup(server).get(); try age(3_700)
        server.respond { _ in (nil, nil, URLError(.notConnectedToInternet)) }
        XCTAssertThrowsError(try lookup(server).get()) { XCTAssertEqual(($0 as? URLError)?.code, .notConnectedToInternet) }
        // The saved copy survives, so the next successful check can still be a revalidation.
        server.respond { _ in self.reply(nil, status: 304) }
        XCTAssertEqual(try lookup(server).get()?.version.versionNumber, "2.0")
    }
    func testExclusionsStillApplyToCachedEntries() throws {
        let server = Server { _ in self.reply(self.catalog()) }
        _ = try lookup(server).get()
        XCTAssertNil(try lookup(server, exclusions: ["fr.fixture.app"]).get())
    }

    // MARK: - Migration

    func testLegacyCatalogCopyIsRemovedOnceReplaced() throws {
        try FileManager.default.createDirectory(at: cache, withIntermediateDirectories: true)
        let legacy = cache.appendingPathComponent("RepositoryCache.json"); let unrelated = cache.appendingPathComponent("CheckResults.json")
        try catalog(version: "1.5").write(to: legacy); try Data("{}".utf8).write(to: unrelated)
        XCTAssertEqual(try lookup(Server { _ in self.reply(self.catalog()) }).get()?.version.versionNumber, "2.0")
        XCTAssertFalse(FileManager.default.fileExists(atPath: legacy.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: unrelated.path))
    }
}
