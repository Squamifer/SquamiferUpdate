// Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
import Foundation

/// Finds an optional store edition without changing the installed app's update provider.
/// Only the selected app is queried. Exact bundle IDs, short-lived caches and shared requests
/// prevent ambiguous matches and repeated traffic while moving through the list.
actor AppStoreAlternativeResolver {
    static let shared = AppStoreAlternativeResolver()
    typealias Lookup = @Sendable (String, String) async throws -> AppStoreEntry?
    private struct Key: Hashable { let bundleIdentifier: String; let country: String }
    private struct Cached { let entry: AppStoreEntry?; let expires: Date }
    private var cache: [Key: Cached] = [:]
    private var requests: [Key: Task<AppStoreEntry?, Error>] = [:]
    private let lookup: Lookup
    private let homebrewAvailable: @Sendable () -> Bool
    private let now: @Sendable () -> Date

    init(homebrewAvailable: @escaping @Sendable () -> Bool = { HomebrewProvider.discover() != nil },
         now: @escaping @Sendable () -> Date = { Date() },
         lookup: @escaping Lookup = { identifier, country in try await AppStoreAlternativeResolver.fetch(bundleIdentifier: identifier, country: country) }) {
        self.homebrewAvailable = homebrewAvailable; self.now = now; self.lookup = lookup
    }

    nonisolated static func isEligible(_ app: App) -> Bool {
        app.source == .homebrew && app.capability == .checkOnly && app.updateAvailable
    }

    func resolve(bundleIdentifier: String, country: String = Locale.current.region?.identifier ?? "US") async -> AppStoreEntry? {
        guard !homebrewAvailable(), !bundleIdentifier.isEmpty else { return nil }
        let key = Key(bundleIdentifier: bundleIdentifier, country: country.uppercased())
        if let cached = cache[key], cached.expires > now() { return cached.entry }
        if let request = requests[key] { return try? await request.value }
        let request = Task {
            let entry = try await lookup(key.bundleIdentifier, key.country)
            return entry.flatMap { $0.bundleIdentifier == key.bundleIdentifier ? $0 : nil }
        }
        requests[key] = request
        let entry: AppStoreEntry?
        let lifetime: TimeInterval
        do { entry = try await request.value; lifetime = 600 }
        catch { entry = nil; lifetime = 30 }
        requests[key] = nil
        // Validate again at this boundary, including injected or future lookup implementations.
        let verified = entry.flatMap { $0.bundleIdentifier == bundleIdentifier ? $0 : nil }
        cache = cache.filter { $0.value.expires > now() }
        if cache.count >= 128, let oldest = cache.min(by: { $0.value.expires < $1.value.expires })?.key { cache[oldest] = nil }
        cache[key] = Cached(entry: verified, expires: now().addingTimeInterval(lifetime))
        return verified
    }

    private static func fetch(bundleIdentifier: String, country: String) async throws -> AppStoreEntry? {
        var url = URLComponents(string: "https://itunes.apple.com/lookup")!
        // desktopSoftware deliberately excludes iPhone/iPad editions with a similar name.
        url.queryItems = [URLQueryItem(name: "bundleId", value: bundleIdentifier),
                         URLQueryItem(name: "entity", value: "desktopSoftware"),
                         URLQueryItem(name: "country", value: country), URLQueryItem(name: "limit", value: "1")]
        guard let endpoint = url.url else { throw MalformedURLError }
        let request = URLRequest(url: endpoint, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 12)
        let (data, response) = try await URLSession.shared.data(for: request)
        let validated = try NetworkPolicy.validate(data: data, response: response, error: nil, maximumBytes: 2_000_000)
        do { return try AppStoreUpdateCheckerOperation.parse(validated, expectedBundleIdentifier: bundleIdentifier) }
        catch UpdateError.updateInfoUnavailable { return nil }
    }
}
