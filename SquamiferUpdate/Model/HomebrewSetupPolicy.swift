// Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
import Foundation

// Availability is proven locally; opening Installer never implies success.
enum HomebrewAvailability: Equatable, Sendable {
    case missing
    case ready(executable: URL, version: String)
    case unusable(executable: URL, reason: String)
}
struct HomebrewPackage: Equatable, Sendable {
    let tag: String
    let url: URL
    let byteCount: Int64
    let sha256: String
}
struct PreparedHomebrewPackage: Sendable {
    let fileURL: URL
    let release: HomebrewPackage
}
protocol HomebrewAvailabilityChecking: Sendable {
    func check() async -> HomebrewAvailability
}
enum HomebrewPackageProgress: Equatable, Sendable {
    case downloading(received: Int64, total: Int64?)
    case verifying
}
protocol HomebrewPackagePreparing: Sendable {
    func prepare(progress: @escaping @Sendable (HomebrewPackageProgress) -> Void) async throws -> PreparedHomebrewPackage
    func validateForOpening(_ package: PreparedHomebrewPackage) async throws
    func discard(_ package: PreparedHomebrewPackage) async
}

enum HomebrewSetupError: LocalizedError {
    case invalidRelease, invalidDownload, invalidPackage, untrustedPackage, assessmentDisabled
    var errorDescription: String? {
        switch self {
        case .invalidRelease: return NSLocalizedString("BrewSetupInvalidRelease", comment: "Invalid official Homebrew release")
        case .invalidDownload: return NSLocalizedString("BrewSetupInvalidDownload", comment: "Incomplete or invalid package download")
        case .invalidPackage: return NSLocalizedString("BrewSetupInvalidPackage", comment: "Package integrity or ownership changed")
        case .assessmentDisabled: return NSLocalizedString("BrewSetupAssessmentDisabled", comment: "macOS installation assessment is disabled")
        case .untrustedPackage: return NSLocalizedString("BrewSetupUntrustedPackage", comment: "macOS could not verify the installer")
        }
    }
}

enum HomebrewSetupPolicy {
    static let endpoint = URL(string: "https://api.github.com/repos/Homebrew/brew/releases/latest")!
    static let documentationURL = URL(string: "https://docs.brew.sh/Installation")!
    static let metadataLimit = 2 * 1024 * 1024
    static let packageLimit: Int64 = 256 * 1024 * 1024

    static func parseRelease(_ data: Data) throws -> HomebrewPackage {
        struct Asset: Decodable { let name: String; let size: Int64; let digest: String?; let browser_download_url: String }
        struct Release: Decodable { let tag_name: String; let html_url: String; let draft: Bool; let prerelease: Bool; let assets: [Asset] }
        guard data.count <= metadataLimit,
              let release = try? JSONDecoder().decode(Release.self, from: data),
              !release.draft, !release.prerelease,
              let version = PublicReleaseVersion(release.tag_name), version >= PublicReleaseVersion("7.0.4")!,
              // Homebrew's stable package tags are unprefixed, canonical semantic versions.
              release.tag_name == version.string,
              release.html_url == "https://github.com/Homebrew/brew/releases/tag/" + release.tag_name else { throw HomebrewSetupError.invalidRelease }
        let assets = release.assets.filter { $0.name == "Homebrew.pkg" }
        guard assets.count == 1, let asset = assets.first,
              asset.size > 0, asset.size <= packageLimit,
              asset.browser_download_url == "https://github.com/Homebrew/brew/releases/download/\(release.tag_name)/Homebrew.pkg",
              let url = URL(string: asset.browser_download_url),
              let digest = asset.digest, digest.hasPrefix("sha256:") else { throw HomebrewSetupError.invalidRelease }
        let hash = String(digest.dropFirst(7))
        guard hash.count == 64, hash.utf8.allSatisfy({ (48...57).contains($0) || (65...70).contains($0) || (97...102).contains($0) }) else { throw HomebrewSetupError.invalidRelease }
        return HomebrewPackage(tag: release.tag_name, url: url, byteCount: asset.size, sha256: hash.lowercased())
    }

    static func acceptsRedirect(_ url: URL, count: Int) -> Bool {
        guard (1...5).contains(count), let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
              parts.scheme == "https", parts.user == nil, parts.password == nil,
              parts.port == nil || parts.port == 443, parts.fragment == nil,
              let host = parts.host, ["github.com", "release-assets.githubusercontent.com", "objects.githubusercontent.com"].contains(host) else { return false }
        return true
    }
}

struct HomebrewAvailabilityChecker: HomebrewAvailabilityChecking {
    private let discover: @Sendable () -> URL?
    private let candidates: @Sendable () -> [URL]
    private let runVersion: @Sendable (URL) async throws -> CommandResult
    init(discover: @escaping @Sendable () -> URL? = { HomebrewProvider.discover() },
         candidates: @escaping @Sendable () -> [URL] = { HomebrewProvider.candidateExecutableURLs() },
         runVersion: @escaping @Sendable (URL) async throws -> CommandResult = { url in
             try await CommandRunner().run(executable: url, arguments: ["--version"], environment: HomebrewProvider.environment(for: url), timeout: 10)
         }) {
        self.discover = discover; self.candidates = candidates; self.runVersion = runVersion
    }
    func check() async -> HomebrewAvailability {
        guard let executable = discover() else {
            // lstat-style attributes also notice a dangling symlink. Never run a rejected candidate.
            if let rejected = candidates().first(where: { (try? FileManager.default.attributesOfItem(atPath: $0.path)) != nil }) {
                return .unusable(executable: rejected, reason: NSLocalizedString("BrewSetupUnsafeExecutable", comment: "Homebrew executable is not trusted"))
            }
            return .missing
        }
        do {
            let result = try await runVersion(executable)
            guard result.exitStatus == 0, result.stdout.count <= 4096,
                  let output = String(data: result.stdout, encoding: .utf8),
                  let line = output.split(separator: "\n", omittingEmptySubsequences: false).first,
                  line.count <= 128, line.hasPrefix("Homebrew "),
                  line.unicodeScalars.allSatisfy({ !CharacterSet.controlCharacters.contains($0) }),
                  let token = line.dropFirst(9).split(separator: " ").first,
                  let version = PublicReleaseVersion(String(token)) else { throw HomebrewSetupError.invalidPackage }
            return .ready(executable: executable, version: version.string)
        } catch {
            return .unusable(executable: executable, reason: NSLocalizedString("BrewSetupVersionFailed", comment: "Homebrew version probe failed"))
        }
    }
}
