//
//  AppStoreUpdateOperation.swift
//  Latest
//
//  Created by Max Langer on 01.07.19.
//  Copyright © 2019 Max Langer. All rights reserved.
//

// Modified for Squamifer Update, 2026-09-11. Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.

import Foundation

/// Compatibility type for the retained AppKit UI. The private installer is disabled.
final class AppStoreUpdateOperation: UpdateOperation, @unchecked Sendable {
    static func prepareForUpdates() throws(InstallHelperError) { throw .installationDisabled }
    init(bundleIdentifier: String, installURL: URL, appIdentifier: App.Bundle.Identifier, appStoreIdentifier: UInt64) {
        super.init(bundleIdentifier: bundleIdentifier, appIdentifier: appIdentifier)
    }
    override func execute() { finish(with: InstallHelperError.installationDisabled) }
}
