//
//  UpdateInstallHelper.swift
//  Latest
//
//  Created by Max Langer on 11.01.26.
//  Copyright © 2026 Max Langer. All rights reserved.
//

// Modified for Squamifer Update, 2026-09-11. Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.

import Foundation

/// Kept as a compatibility boundary for UI call sites; never registers a root service.
actor InstallHelper {
    static let shared = InstallHelper()
    static func verifyAvailability() throws(InstallHelperError) { throw .installationDisabled }
    static func installHelper() throws { throw InstallHelperError.installationDisabled }
}

enum InstallHelperError: LocalizedError {
    case installHelperNotRegistered
    case installHelperRequiresApproval
    case installationDisabled

    var errorDescription: String? {
        NSLocalizedString("AppStoreExternalExplanation", comment: "Why App Store installation is external")
    }
}
