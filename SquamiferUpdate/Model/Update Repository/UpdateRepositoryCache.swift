//
//  UpdateRepositoryCache.swift
//  Latest
//
//  Created by Max Langer on 10.12.23.
//  Copyright © 2023 Max Langer. All rights reserved.
//

// Modified for Squamifer Update, 2026-12-28. Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
import Foundation

/// Reduced local copy of the Homebrew catalog.
///
/// The published file weighs about 20 MB, of which matching needs about 1 MB. Only that part is kept,
/// with the server's entity tag so an expired copy can be confirmed without downloading it again.
struct UpdateRepositoryCache {
    struct Contents {
        let entityTag: String?
        let entries: [UpdateRepository.Entry]
    }
    private struct Stored: Codable {
        /// Raise this when the stored fields or the way they are derived from the catalog change.
        static let currentFormat = 1
        let format: Int
        let entityTag: String?
        let entries: [UpdateRepository.Entry.Cached]
    }

    /// Duration after which the cache must be confirmed by the server. (1 hour in seconds)
    private static let lifetime: TimeInterval = 1 * 60 * 60

    private let file: URL
    /// Complete catalog stored by versions up to 1.2.1.
    private let legacyFile: URL

    init(directory: URL) {
        file = directory.appendingPathComponent("CatalogIndex.json")
        legacyFile = directory.appendingPathComponent("RepositoryCache.json")
    }

    /// Whether the last server confirmation is recent enough. A date in the future is never trusted.
    var isFresh: Bool {
        guard let date = try? FileManager.default.attributesOfItem(atPath: file.path)[.modificationDate] as? Date else { return false }
        return (0..<Self.lifetime).contains(Date().timeIntervalSince(date))
    }

    func read() -> Contents? {
        guard let data = try? Data(contentsOf: file), let stored = try? JSONDecoder().decode(Stored.self, from: data),
              stored.format == Stored.currentFormat, !stored.entries.isEmpty else { return nil }
        return Contents(entityTag: stored.entityTag, entries: stored.entries.map { UpdateRepository.Entry(cached: $0) })
    }

    /// Best effort: without a usable cache the next check downloads the catalog.
    func write(_ entries: [UpdateRepository.Entry], entityTag: String?) {
        guard !entries.isEmpty,
              let data = try? JSONEncoder().encode(Stored(format: Stored.currentFormat, entityTag: entityTag, entries: entries.map(\.cached))) else { return }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard (try? data.write(to: file, options: .atomic)) != nil else { return }
        try? FileManager.default.removeItem(at: legacyFile)
    }

    /// Records that the server confirmed the saved entries.
    func renew() {
        try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: file.path)
    }
}
