// Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
// Standalone disposable host. Never included in the shipping application.
import AppKit
import Sparkle

final class Probe: NSObject, NSApplicationDelegate, SPUUserDriver, SPUUpdaterDelegate {
    var updater: SPUUpdater?
    var cancellation: (() -> Void)?
    let root = URL(fileURLWithPath: ProcessInfo.processInfo.environment["SQUAMIFER_PROBE_ROOT"]!)
    let scenario = ProcessInfo.processInfo.environment["SQUAMIFER_PROBE_SCENARIO"] ?? "install"
    var completed = false
    var stages: [String] = []
    private var target: URL { root.appendingPathComponent("Recette été/Fixture.app") }
    private var expectsInstallation: Bool { scenario == "install" || scenario == "unicode-notes" }
    func applicationDidFinishLaunching(_ notification: Notification) {
        guard let host = Bundle(url: target), host.bundleIdentifier?.hasPrefix("fr.squamifer.SparkleFixture.") == true else { finish(error: "Invalid isolated target"); return }
        updater = SPUUpdater(hostBundle: host, applicationBundle: host, userDriver: self, delegate: self)
        do { try updater!.start(); updater!.checkForUpdates() } catch { finish(error: String(describing: error)) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 90) { self.finish(error: "Timeout") }
    }
    func finish(error: String? = nil) {
        guard !completed else { return }; completed = true
        let plistURL = target.appendingPathComponent("Contents/Info.plist")
        let info = (try? Data(contentsOf: plistURL)).flatMap { try? PropertyListSerialization.propertyList(from: $0, format: nil) as? [String: Any] }
        let installed = info?["CFBundleVersion"] as? String ?? "missing"
        let expected = expectsInstallation ? "2" : "1"
        let reachedNetwork = scenario != "interrupted" || stages.contains("download")
        let passed = installed == expected && reachedNetwork && (expectsInstallation ? error == nil : error != nil)
        let result: [String: Any] = ["scenario": scenario, "passed": passed, "installedBuild": installed, "stages": stages, "error": error ?? ""]
        if let data = try? JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted, .sortedKeys]) { try? data.write(to: root.appendingPathComponent("result-\(scenario).json")) }
        exit(passed ? 0 : 1)
    }
    func updaterShouldRelaunchApplication(_ updater: SPUUpdater) -> Bool { false }
    func show(_ request: SPUUpdatePermissionRequest, reply: @escaping (SUUpdatePermissionResponse) -> Void) { reply(.init(automaticUpdateChecks: false, sendSystemProfile: false)) }
    func showUserInitiatedUpdateCheck(cancellation: @escaping () -> Void) { self.cancellation = cancellation; stages.append("checking") }
    func showUpdateFound(with item: SUAppcastItem, state: SPUUserUpdateState, reply: @escaping (SPUUserUpdateChoice) -> Void) {
        guard item.versionString == "2", item.fileURL?.host == "localhost" else { reply(.dismiss); finish(error: "Unexpected fixture update"); return }
        if scenario == "unicode-notes" {
            let expectedURL = item.fileURL?.deletingLastPathComponent().appendingPathComponent("Fixture.html")
            guard item.itemDescription?.contains("Recette SU-121 — mise à jour") == true,
                  let expectedURL, item.releaseNotesURL == expectedURL else {
                reply(.dismiss)
                finish(error: "Signed embedded notes or the normalized notes link were not read")
                return
            }
            stages.append("signed-notes")
        }
        stages.append("found"); reply(.install)
    }
    func showDownloadInitiated(cancellation: @escaping () -> Void) {
        stages.append("download")
        if scenario == "cancel" { cancellation(); finish(error: "cancelled") }
    }
    func showDownloadDidReceiveExpectedContentLength(_ length: UInt64) {}
    func showDownloadDidReceiveData(ofLength length: UInt64) {}
    func showDownloadDidStartExtractingUpdate() { stages.append("extracting") }
    func showExtractionReceivedProgress(_ progress: Double) {}
    func showReady(toInstallAndRelaunch reply: @escaping (SPUUserUpdateChoice) -> Void) { stages.append("ready"); reply(.install) }
    func showInstallingUpdate(withApplicationTerminated terminated: Bool, retryTerminatingApplication: @escaping () -> Void) { stages.append("installing") }
    func showUpdateInstalledAndRelaunched(_ relaunched: Bool, acknowledgement: @escaping () -> Void) { stages.append("installed"); acknowledgement(); finish() }
    func showUpdateNotFoundWithError(_ error: Error, acknowledgement: @escaping () -> Void) { acknowledgement(); finish(error: String(reflecting: error)) }
    func showUpdaterError(_ error: Error, acknowledgement: @escaping () -> Void) { acknowledgement(); finish(error: String(reflecting: error)) }
    func showCanCheck(forUpdates canCheck: Bool) {}
    func dismissUserInitiatedUpdateCheck() {}
    func showUpdateReleaseNotes(with data: SPUDownloadData) {}
    func showUpdateReleaseNotesFailedToDownloadWithError(_ error: Error) {}
    func showSendingTerminationSignal() {}
    func showUpdateInFocus() {}
    func dismissUpdateInstallation() {}
}
let probe = Probe()
NSApplication.shared.delegate = probe
NSApplication.shared.setActivationPolicy(.accessory)
NSApplication.shared.run()
