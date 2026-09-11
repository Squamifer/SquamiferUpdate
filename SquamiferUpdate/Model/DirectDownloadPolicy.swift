// Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
import Foundation
import CryptoKit

/// Policy boundary only. No catalog, generic archive extraction or bundle replacement is enabled.
enum DirectDownloadProvider {
    static let isEnabled = false
}

struct DirectUpdateMetadata: Codable {
    enum PackageType: String, Codable { case zip, dmg }
    let bundleIdentifier: String
    let publisherTeam: String
    let version: String
    let build: String?
    let downloadURL: URL
    let sha256: String
    let packageType: PackageType

    var expectedVersion: Version { Version(versionNumber: version, buildNumber: build) }
    func validate(installed: App.Bundle, verifiedPublisherTeam: String) throws {
        guard NetworkPolicy.isHTTPS(downloadURL), sha256.range(of: "^[a-fA-F0-9]{64}$", options: .regularExpression) != nil,
              CallerIdentityPolicy.requirement(team: publisherTeam) != nil,
              !version.isEmpty, version.utf16.count <= 512, (build?.utf16.count ?? 0) <= 512 else { throw DirectDownloadError.invalidMetadata }
        guard bundleIdentifier == installed.bundleIdentifier, publisherTeam == verifiedPublisherTeam else { throw DirectDownloadError.identityMismatch }
        guard expectedVersion > installed.version else { throw DirectDownloadError.invalidMetadata }
    }
}

enum DirectDownloadError: LocalizedError {
    case invalidMetadata, identityMismatch, integrityMismatch, packageMismatch, notNotarized
    var errorDescription: String? { NSLocalizedString("DirectError_\(self)", comment: "Direct download trust check failed") }
}

enum DirectDownloadPolicy {
    /// Caller must stage the download privately. This function never extracts or executes an archive.
    static func verifyArchive(_ url: URL, metadata: DirectUpdateMetadata) throws {
        let values = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        guard values.isRegularFile == true, values.isSymbolicLink != true,
              let size = values.fileSize, size > 0, size <= 4_000_000_000 else { throw DirectDownloadError.packageMismatch }
        let handle = try FileHandle(forReadingFrom: url); defer { try? handle.close() }
        let prefix = try handle.read(upToCount: 4) ?? Data()
        switch metadata.packageType {
        case .zip:
            guard prefix == Data([0x50, 0x4b, 0x03, 0x04]) || prefix == Data([0x50, 0x4b, 0x05, 0x06]) else { throw DirectDownloadError.packageMismatch }
        case .dmg:
            guard size >= 512 else { throw DirectDownloadError.packageMismatch }
            try handle.seek(toOffset: UInt64(size - 512))
            guard try handle.read(upToCount: 4) == Data("koly".utf8) else { throw DirectDownloadError.packageMismatch }
        }
        try handle.seek(toOffset: 0)
        var hasher = SHA256()
        while let block = try handle.read(upToCount: 1_048_576), !block.isEmpty {
            if Task.isCancelled { throw CancellationError() }
            hasher.update(data: block)
        }
        let digest = hasher.finalize().map { String(format: "%02x", $0) }.joined()
        guard digest == metadata.sha256.lowercased() else { throw DirectDownloadError.integrityMismatch }
    }
    /// Verifies a staged .app after a future reviewed extractor. No replacement action exists here.
    static func validateStagedApp(_ staged: URL, installed: App.Bundle, metadata: DirectUpdateMetadata) async throws -> App.Bundle {
        let verified = try await Task.detached(priority: .utility) {
            let currentTeam = try InstallationValidator.teamIdentifier(at: installed.fileURL)
            try metadata.validate(installed: installed, verifiedPublisherTeam: currentTeam)
            return try InstallationValidator.validate(at: staged, bundleIdentifier: installed.bundleIdentifier, version: metadata.expectedVersion, teamIdentifier: currentTeam)
        }.value
        let assessment = try await CommandRunner().run(executable: URL(fileURLWithPath: "/usr/sbin/spctl"), arguments: ["--assess", "--type", "execute", "--verbose=4", staged.path], environment: ["PATH": "/usr/bin:/bin:/usr/sbin:/sbin"], timeout: 60)
        guard acceptsGatekeeperEvidence(status: assessment.exitStatus, output: String(decoding: assessment.stderr + assessment.stdout, as: UTF8.self)) else { throw DirectDownloadError.notNotarized }
        return verified
    }
    static func acceptsGatekeeperEvidence(status: Int32, output: String) -> Bool {
        status == 0 && output.contains("source=Notarized Developer ID") && !output.lowercased().contains("override=") && !output.lowercased().contains("disabled")
    }
}
