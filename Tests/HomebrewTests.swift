// Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
import XCTest
@testable import SquamiferUpdate

final class HomebrewTests: XCTestCase {
    private var root: URL!
    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("Squamifer-brew-test-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }
    override func tearDownWithError() throws { try FileManager.default.removeItem(at: root) }
    private var metadata: [String: Any] {
        ["token": "fixture", "tap": "homebrew/cask", "version": "2.0,20", "installed": "1.0,10", "sha256": String(repeating: "a", count: 64),
         "url": "https://example.com/fixture.zip", "outdated": true, "disabled": false, "pinned": false, "depends_on": ["macos": [">=": ["26"]]],
         "artifacts": [["app": ["Fixture.app"]], ["uninstall": [["quit": "fr.fixture.app"]]]]]
    }
    private func decode(_ values: [String: Any]) throws -> [ManagedCask] {
        try ManagedCask.decode(JSONSerialization.data(withJSONObject: ["casks": [values]]))
    }
    private func fixture() throws -> App.Bundle {
        let url = root.appendingPathComponent("Fixture.app")
        try FileManager.default.createDirectory(at: url.appendingPathComponent("Contents"), withIntermediateDirectories: true)
        let plist = ["CFBundleName": "Fixture", "CFBundleIdentifier": "fr.fixture.app", "CFBundlePackageType": "APPL", "CFBundleShortVersionString": "1.0", "CFBundleVersion": "10"]
        try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0).write(to: url.appendingPathComponent("Contents/Info.plist"))
        return try XCTUnwrap(BundleCollector.bundle(forAppAt: url))
    }
    private func receipt(for app: App.Bundle) throws -> URL {
        let room = root.appendingPathComponent("Caskroom")
        let version = room.appendingPathComponent("fixture/1.0,10")
        try FileManager.default.createDirectory(at: version, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: version.appendingPathComponent("Fixture.app"), withDestinationURL: app.fileURL)
        return room
    }
    private func executable(_ script: String, name: String = "brew") throws -> URL {
        let path = root.appendingPathComponent(name)
        try Data(("#!/bin/sh\n" + script).utf8).write(to: path)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: path.path)
        return path
    }
    private func fakeBrew() throws -> URL {
        try JSONSerialization.data(withJSONObject: ["casks": [metadata]]).write(to: root.appendingPathComponent("metadata.json"))
        return try executable("""
        base=$(/usr/bin/dirname "$0")
        case "$1" in
          --caskroom) printf '%s/Caskroom\\n' "$base" ;;
          info) /bin/cat "$base/metadata.json" ;;
          upgrade)
            printf '%s\\n' "$@" > "$base/arguments.txt"
            printf 'Downloading fixture\\n'
            printf 'diagnostic fixture\\n' >&2
            /usr/bin/plutil -replace CFBundleShortVersionString -string 2.0 "$base/Fixture.app/Contents/Info.plist"
            /usr/bin/plutil -replace CFBundleVersion -string 20 "$base/Fixture.app/Contents/Info.plist"
            ;;
          *) exit 42 ;;
        esac
        """)
    }
    func testAcceptsRestrictedOfficialAppCask() throws { XCTAssertEqual(try decode(metadata).count, 1) }
    func testRejectsShellTokensTraversalLatestAndHTTP() throws {
        for (key, value) in [("token", "x;touch bad"), ("token", "--help"), ("token", "../app"), ("version", "latest"), ("installed", ""), ("sha256", "no_check"), ("tap", "third/party"), ("url", "http://example.com/app.zip")] {
            var candidate = metadata; candidate[key] = value; XCTAssertTrue(try decode(candidate).isEmpty, key)
        }
    }
    func testRejectsScriptsPackagesAmbiguousAppsAndMalformedArtifacts() throws {
        let cases: [[[String: Any]]] = [
            [["pkg": ["Installer.pkg"]]], [["preflight": "script"], ["app": ["Fixture.app"]]],
            [["app": ["Fixture.app"]], ["app": ["Other.app"]]], [["app": ["../Fixture.app"]]],
            [["app": ["Fixture.app", ["target": "Other.app"]]]], [["app": ["Fixture.app"]], ["uninstall": "script"]],
            [["app": ["Fixture.app"]], ["uninstall": [["script": "bad"]]]]
        ]
        for artifacts in cases { var item = metadata; item["artifacts"] = artifacts; XCTAssertTrue(try decode(item).isEmpty) }
    }
    func testRejectsPinnedDisabledAndExtraDependencies() throws {
        for key in ["pinned", "disabled"] { var item = metadata; item[key] = true; XCTAssertTrue(try decode(item).isEmpty) }
        var item = metadata; item["depends_on"] = ["formula": ["other"]]; XCTAssertTrue(try decode(item).isEmpty)
    }
    func testRequiresReceiptPointingToExactBundleAndInstalledVersion() throws {
        let app = try fixture(), cask = try XCTUnwrap(decode(metadata).first)
        XCTAssertFalse(cask.owns(app, caskroom: root.appendingPathComponent("Caskroom")))
        let room = try receipt(for: app); XCTAssertTrue(cask.owns(app, caskroom: room))
        var item = metadata; item["installed"] = "1.1,10"
        XCTAssertFalse(try XCTUnwrap(decode(item).first).owns(app, caskroom: room))
    }
    func testReceiptParentCannotEscapeCaskroom() throws {
        let app = try fixture(); let room = try receipt(for: app)
        let directory = room.appendingPathComponent("fixture")
        let external = root.appendingPathComponent("escaped")
        try FileManager.default.moveItem(at: directory, to: external)
        try FileManager.default.createSymbolicLink(at: directory, withDestinationURL: external)
        XCTAssertFalse(try XCTUnwrap(decode(metadata).first).owns(app, caskroom: room))
    }
    func testMalformedRootFailsExplicitly() { XCTAssertThrowsError(try ManagedCask.decode(Data("{}".utf8))) }
    func testCaskCannotQuitUnrelatedApplication() throws {
        let app = try fixture(), room = try receipt(for: app)
        var item = metadata; item["artifacts"] = [["app": ["Fixture.app"]], ["uninstall": [["quit": "other.publisher"]]]]
        XCTAssertFalse(try XCTUnwrap(decode(item).first).owns(app, caskroom: room))
    }
    func testHomebrewOperationsAreSerializedByQueue() {
        let queue = UpdateQueue(history: nil); queue.isSuspended = true
        let first = UpdateOperation(bundleIdentifier: "first", appIdentifier: root.appendingPathComponent("First.app"))
        let second = UpdateOperation(bundleIdentifier: "second", appIdentifier: root.appendingPathComponent("Second.app"))
        first.provider = .homebrew; second.provider = .homebrew
        queue.addOperation(first); queue.addOperation(second)
        XCTAssertTrue(second.dependencies.contains(where: { $0 === first }))
        first.cancel(); second.cancel(); queue.isSuspended = false
    }
    func testDiscoveryAcceptsConfiguredSafeExecutable() throws {
        let path = try executable("exit 0")
        XCTAssertEqual(HomebrewProvider.discover(path: "", configured: path.path), path)
    }
    func testDiscoveryRejectsWritableExecutableAndRelativeConfiguration() throws {
        let path = try executable("exit 0"); try FileManager.default.setAttributes([.posixPermissions: 0o777], ofItemAtPath: path.path)
        XCTAssertNotEqual(HomebrewProvider.discover(path: "", configured: path.path), path)
        XCTAssertNotEqual(HomebrewProvider.discover(path: "", configured: "relative/brew")?.path, "relative/brew")
    }
    func testControlledEnvironmentDisablesAutoUpdateAndInteractiveInput() {
        let env = HomebrewProvider.environment(for: URL(fileURLWithPath: "/test/brew"))
        XCTAssertEqual(env["HOMEBREW_NO_AUTO_UPDATE"], "1"); XCTAssertEqual(env["NONINTERACTIVE"], "1"); XCTAssertNil(env["SUDO_ASKPASS"])
    }
    func testProcessPreservesArgumentsStdoutStderrAndExitStatus() async throws {
        let command = try executable("printf '%s' \"$1\"; printf 'error text' >&2; exit 7")
        let literal = "$(touch NEVER); space & literal"
        let result = try await CommandRunner().run(executable: command, arguments: [literal], environment: [:])
        XCTAssertEqual(String(decoding: result.stdout, as: UTF8.self), literal)
        XCTAssertEqual(String(decoding: result.stderr, as: UTF8.self), "error text"); XCTAssertEqual(result.exitStatus, 7)
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("NEVER").path))
    }
    func testProcessDrainsBothLargePipes() async throws {
        let command = try executable("/usr/bin/yes out | /usr/bin/head -c 100000; /usr/bin/yes err | /usr/bin/head -c 100000 >&2")
        let result = try await CommandRunner().run(executable: command, arguments: [], environment: [:], timeout: 5)
        XCTAssertEqual(result.stdout.count, 100000); XCTAssertEqual(result.stderr.count, 100000)
    }
    func testProcessTimeoutIsReported() async throws {
        let command = try executable("exec /bin/sleep 20")
        do { _ = try await CommandRunner().run(executable: command, arguments: [], environment: [:], timeout: 0.1); XCTFail("Timeout ignored") }
        catch { XCTAssertEqual((error as NSError).code, NSURLErrorTimedOut) }
    }
    func testProcessCancellationIsReported() async throws {
        let command = try executable("exec /bin/sleep 20")
        let task = Task { try await CommandRunner().run(executable: command, arguments: [], environment: [:]) }
        try await Task.sleep(for: .milliseconds(100)); task.cancel()
        do { _ = try await task.value; XCTFail("Cancellation ignored") } catch { XCTAssertTrue(error is CancellationError) }
    }
    func testFakeBrewUpdatesOnlyTemporaryBundleThenRescans() async throws {
        let app = try fixture(); _ = try receipt(for: app); let brew = try fakeBrew()
        // Fixture identity provider: the unsigned temp bundle is never accepted by production policy.
        let provider = HomebrewProvider(executable: brew, signatureCheck: { _ in "FIXTURE123" })
        let inventory = try await provider.snapshot()
        XCTAssertEqual(inventory.2.count, 1)
        XCTAssertTrue(try XCTUnwrap(inventory.2.first).owns(app, caskroom: inventory.1), "Receipt mismatch at \(inventory.1.path)")
        XCTAssertTrue(FileManager.default.isWritableFile(atPath: app.fileURL.deletingLastPathComponent().path))
        let maybePlan = try await provider.plan(for: app); let plan = try XCTUnwrap(maybePlan)
        try await provider.install(plan, output: { _, _ in })
        let argv = try String(contentsOf: root.appendingPathComponent("arguments.txt"), encoding: .utf8)
        XCTAssertEqual(argv, "upgrade\n--cask\n--verbose\nfixture\n")
        let updated = try InstallationValidator.validate(at: app.fileURL, bundleIdentifier: app.bundleIdentifier, version: Version(versionNumber: "2.0", buildNumber: "20"), teamIdentifier: nil)
        XCTAssertEqual(updated.version.versionNumber, "2.0")
    }
    func testReceiptChangePreventsFakeBrewUpgrade() async throws {
        let app = try fixture(); let room = try receipt(for: app); let brew = try fakeBrew()
        let provider = HomebrewProvider(executable: brew, signatureCheck: { _ in "FIXTURE123" })
        let maybePlan = try await provider.plan(for: app); let plan = try XCTUnwrap(maybePlan)
        try FileManager.default.removeItem(at: room.appendingPathComponent("fixture/1.0,10/Fixture.app"))
        do { try await provider.install(plan, output: { _, _ in }); XCTFail("Changed receipt accepted") } catch {}
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("arguments.txt").path))
    }
    func testUnsignedAppNeverGetsProductionInstallationPlan() async throws {
        let app = try fixture(); _ = try receipt(for: app); let provider = HomebrewProvider(executable: try fakeBrew())
        let plan = try await provider.plan(for: app); XCTAssertNil(plan)
    }
}
