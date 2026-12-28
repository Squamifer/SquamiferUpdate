// Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
import Foundation
import Security

enum InstallationValidationError: LocalizedError {
    case unreadableBundle, bundleIdentifierMismatch, versionMismatch, invalidSignature, teamIdentifierMismatch
    var errorDescription: String? {
        switch self {
        case .unreadableBundle: return NSLocalizedString("ValidationUnreadable", comment: "Installed app cannot be read")
        case .bundleIdentifierMismatch: return NSLocalizedString("ValidationBundleID", comment: "Unexpected app identity")
        case .versionMismatch: return NSLocalizedString("ValidationVersion", comment: "Expected version not installed")
        case .invalidSignature: return NSLocalizedString("ValidationSignature", comment: "Invalid publisher signature")
        case .teamIdentifierMismatch: return NSLocalizedString("ValidationTeam", comment: "Publisher changed")
        }
    }
}

enum InstallationValidator {
    static func validate(at url: URL, bundleIdentifier: String, version: Version, teamIdentifier: String?) throws -> App.Bundle {
        guard let bundle = BundleCollector.bundle(forAppAt: url) else { throw InstallationValidationError.unreadableBundle }
        guard bundle.bundleIdentifier == bundleIdentifier else { throw InstallationValidationError.bundleIdentifierMismatch }
        // Every expected field must match. Unknown fields never imply installation success.
        if let expected = version.versionNumber, bundle.version.versionNumber != expected { throw InstallationValidationError.versionMismatch }
        if let expected = version.buildNumber, bundle.version.buildNumber != expected { throw InstallationValidationError.versionMismatch }
        guard !version.isEmpty else { throw InstallationValidationError.versionMismatch }
        if let teamIdentifier {
            let installedTeam = try self.teamIdentifier(at: url)
            guard installedTeam == teamIdentifier else { throw InstallationValidationError.teamIdentifierMismatch }
        }
        return bundle
    }

    /// Team written in the signature, without checking that the bundle still matches it.
    ///
    /// Reads one small file where `teamIdentifier(at:)` hashes the whole application. Good enough to describe an
    /// application, never to decide that one may be replaced.
    static func declaredTeamIdentifier(at url: URL) -> String? {
        var code: SecStaticCode?
        guard url.isFileURL, SecStaticCodeCreateWithPath(url as CFURL, [], &code) == errSecSuccess, let code else { return nil }
        return try? signingTeam(of: code)
    }

    static func teamIdentifier(at url: URL) throws -> String {
        var code: SecStaticCode?
        guard url.isFileURL, SecStaticCodeCreateWithPath(url as CFURL, [], &code) == errSecSuccess, let code,
              SecStaticCodeCheckValidity(code, SecCSFlags(rawValue: kSecCSStrictValidate | kSecCSCheckAllArchitectures | kSecCSCheckNestedCode), nil) == errSecSuccess else {
            throw InstallationValidationError.invalidSignature
        }
        return try signingTeam(of: code)
    }

    private static func signingTeam(of code: SecStaticCode) throws -> String {
        var information: CFDictionary?
        guard SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation), &information) == errSecSuccess,
              let values = information as? [String: Any], let team = values[kSecCodeInfoTeamIdentifier as String] as? String,
              !team.isEmpty else { throw InstallationValidationError.invalidSignature }
        return team
    }
}
