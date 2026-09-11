//
//  InstallerProtocol.swift
//  Installer
//
//  Created by Max Langer on 06.01.26.
//  Copyright © 2026 Max Langer. All rights reserved.
//

// Modified for Squamifer Update, 2026-09-11. Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.

import Foundation

/// No caller-supplied paths, commands, receipts or privileged writes are accepted.
@objc protocol UpdateInstallerProtocol {
    func serviceStatus(reply: @escaping (String) -> Void)
}
