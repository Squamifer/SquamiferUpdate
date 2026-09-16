// Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
import Foundation

struct PublicReleaseVersion: Comparable, Sendable {
    let major: Int, minor: Int, patch: Int
    init?(_ value: String) {
        let value = value.hasPrefix("v") ? String(value.dropFirst()) : value
        guard value.count <= 32 else { return nil }
        let parts = value.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3, parts.allSatisfy({ !$0.isEmpty && $0.allSatisfy { $0.isASCII && $0.isNumber } && ($0.count == 1 || $0.first != "0") }),
              let major = Int(parts[0]), let minor = Int(parts[1]), let patch = Int(parts[2]) else { return nil }
        self.major = major; self.minor = minor; self.patch = patch
    }
    static func < (lhs: Self, rhs: Self) -> Bool { (lhs.major, lhs.minor, lhs.patch) < (rhs.major, rhs.minor, rhs.patch) }
    var string: String { "\(major).\(minor).\(patch)" }
}

struct GitHubPublicRelease: Sendable {
    let version: PublicReleaseVersion
    let pageURL: URL
}

enum GitHubReleaseError: LocalizedError {
    case notPublished, unavailable, invalidResponse
    var errorDescription: String? {
        switch self {
        case .notPublished: return NSLocalizedString("GitHubUpdateNotPublished", comment: "No published release yet")
        case .unavailable: return NSLocalizedString("GitHubUpdateUnavailable", comment: "GitHub service unavailable")
        case .invalidResponse: return NSLocalizedString("GitHubUpdateInvalid", comment: "Invalid release metadata")
        }
    }
}

/// Anonymous, user-initiated check. It never executes assets or trusts an arbitrary download URL.
enum GitHubReleaseChecker {
    static let repository = "Squamifer/SquamiferUpdate"
    static let endpoint = URL(string: "https://api.github.com/repos/\(repository)/releases/latest")!
    static let releasesURL = URL(string: "https://github.com/\(repository)/releases")!

    static func latest() async throws -> GitHubPublicRelease {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 12; configuration.timeoutIntervalForResource = 20
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        var request = URLRequest(url: endpoint)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("SquamiferUpdate", forHTTPHeaderField: "User-Agent")
        let (bytes, response) = try await session.bytes(for: request)
        try validate(response)
        var data = Data()
        for try await byte in bytes {
            try Task.checkCancellation()
            guard data.count < 1_000_000 else { throw GitHubReleaseError.invalidResponse }
            data.append(byte)
        }
        return try parse(data)
    }

    static func validate(_ response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse, http.url == endpoint else { throw GitHubReleaseError.invalidResponse }
        if http.statusCode == 404 { throw GitHubReleaseError.notPublished }
        guard http.statusCode == 200 else { throw GitHubReleaseError.unavailable }
        guard response.expectedContentLength <= 1_000_000 else { throw GitHubReleaseError.invalidResponse }
    }

    static func parse(_ data: Data) throws -> GitHubPublicRelease {
        struct Response: Decodable {
            let tag_name: String; let html_url: URL; let draft: Bool; let prerelease: Bool
        }
        guard data.count <= 1_000_000, let release = try? JSONDecoder().decode(Response.self, from: data),
              !release.draft, !release.prerelease, let version = PublicReleaseVersion(release.tag_name) else { throw GitHubReleaseError.invalidResponse }
        let expected = URL(string: "https://github.com/\(repository)/releases/tag/\(release.tag_name)")!
        guard release.html_url == expected else { throw GitHubReleaseError.invalidResponse }
        return GitHubPublicRelease(version: version, pageURL: expected)
    }
}
