//
//  UpdateInstallHelperAlert.swift
//  Latest
//
//  Created by Max Langer on 31.01.26.
//  Copyright © 2026 Max Langer. All rights reserved.
//

import AppKit

/// Explains the controlled external action without requesting privileges.
enum UpdateInstallHelperAlert {
    static func present(with error: InstallHelperError, fallbackURL: URL) {
        guard let window = NSApplication.shared.mainWindow else { return }
        let alert = NSAlert(error: error)
        alert.messageText = NSLocalizedString("AppStoreSource", comment: "App Store")
        alert.informativeText = error.localizedDescription
        alert.addButton(withTitle: NSLocalizedString("OpenAction", comment: "Open"))
        alert.addButton(withTitle: NSLocalizedString("CancelAction", comment: "Cancel"))
        alert.beginSheetModal(for: window) { response in
            if response == .alertFirstButtonReturn { NSWorkspace.shared.open(fallbackURL) }
        }
    }
}
