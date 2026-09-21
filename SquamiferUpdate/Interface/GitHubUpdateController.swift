// Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
import AppKit

/// Uses an ordinary native sheet and leaves installation of public DMGs to the user.
@MainActor final class GitHubUpdateController {
    private var task: Task<Void, Never>?
    private var alert: NSAlert?
    private var releaseURL: URL?

    func check() {
        guard alert == nil else { return }
        guard let parent = NSApp.mainWindow ?? NSApp.keyWindow else { return }
        let alert = NSAlert()
        alert.messageText = NSLocalizedString("GitHubUpdateChecking", comment: "Checking public releases")
        alert.informativeText = NSLocalizedString("GitHubUpdateCheckingDetail", comment: "GitHub check destination")
        alert.addButton(withTitle: NSLocalizedString("CancelAction", comment: "Cancel"))
        let indicator = NSProgressIndicator(frame: NSRect(x: 0, y: 0, width: 280, height: 12))
        indicator.style = .bar; indicator.isIndeterminate = true; indicator.startAnimation(nil)
        alert.accessoryView = indicator
        self.alert = alert; releaseURL = nil
        alert.beginSheetModal(for: parent) { [weak self] response in
            guard let self else { return }
            self.task?.cancel(); self.task = nil; self.alert = nil
            if response == .alertFirstButtonReturn, let url = self.releaseURL { NSWorkspace.shared.open(url) }
            self.releaseURL = nil
        }
        task = Task { [weak self, weak alert] in
            let result: Result<GitHubPublicRelease, Error>
            do { result = .success(try await GitHubReleaseChecker.latest()) }
            catch { result = .failure(error) }
            guard let self, let alert, self.alert === alert, !Task.isCancelled else { return }
            indicator.stopAnimation(nil); indicator.isHidden = true; indicator.removeFromSuperview(); alert.accessoryView = nil
            alert.buttons[0].title = NSLocalizedString("GitHubUpdateClose", comment: "Close update sheet")
            switch result {
            case .success(let release):
                let installed = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
                if let version = PublicReleaseVersion(installed), release.version <= version {
                    alert.messageText = NSLocalizedString("GitHubUpdateCurrent", comment: "App is current")
                    alert.informativeText = String(format: NSLocalizedString("GitHubUpdateCurrentDetail", comment: "Installed version"), installed, release.version.string)
                } else {
                    self.releaseURL = release.pageURL
                    alert.messageText = String(format: NSLocalizedString("GitHubUpdateAvailable", comment: "New public version"), release.version.string)
                    alert.informativeText = NSLocalizedString("GitHubUpdateManualInstall", comment: "Manual installation from GitHub")
                    alert.buttons[0].title = NSLocalizedString("GitHubUpdateViewRelease", comment: "View official release")
                    alert.addButton(withTitle: NSLocalizedString("GitHubUpdateClose", comment: "Close"))
                }
            case .failure(let error):
                alert.messageText = NSLocalizedString("GitHubUpdateFailed", comment: "Check failed")
                alert.informativeText = error.localizedDescription
            }
            alert.layout()
        }
    }
}
