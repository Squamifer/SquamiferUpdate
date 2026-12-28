//
//  UpdateRepository.swift
//  Latest
//
//  Created by Max Langer on 01.10.23.
//  Copyright © 2023 Max Langer. All rights reserved.
//

// Modified for Squamifer Update, 2026-12-28. Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
import Foundation
import os

/// Serialized catalog loading. Association is never proof of Homebrew ownership.
/// All mutable state is confined to `queue`.
final class UpdateRepository: @unchecked Sendable {
    private let queue = DispatchQueue(label: "fr.squamifer.Update.repository", qos: .utility)
    private var entries: [Entry] = []
    private var loadError: Error?
    private var pending: [() -> Void]? = []
    private var exclusions: Set<String> = []
    static let catalogURL = URL(string: "https://formulae.brew.sh/api/cask.json")!
    /// The catalog keeps growing: it passed the 20 MB default of `NetworkPolicy` in December 2026.
    static let maximumCatalogBytes = 64_000_000
    typealias Fetch = (URLRequest, @escaping @Sendable (Data?, URLResponse?, Error?) -> Void) -> Void
    init(data: Data, exclusions: Set<String> = []) {
        self.exclusions = exclusions
        do { entries = try Self.parse(data) } catch { loadError = error }
        pending = nil
    }
    init(cacheDirectory: URL, exclusions: Set<String> = [], fetch: @escaping Fetch) {
        self.exclusions = exclusions
        queue.async { self.load(cacheDirectory: cacheDirectory, fetch: fetch) }
    }
    static func newRepository() -> UpdateRepository {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        return UpdateRepository(cacheDirectory: caches.appendingPathComponent("fr.squamifer.Update"), exclusions: bundledExclusions()) { request, completion in
            URLSession.shared.dataTask(with: request, completionHandler: completion).resume()
        }
    }
    private static func bundledExclusions() -> Set<String> {
        guard let url = Bundle.main.url(forResource: "ExcludedAppIdentifiers", withExtension: "plist"),
              let data = try? Data(contentsOf: url),
              let values = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String] else { return [] }
        return Set(values)
    }
    static func parse(_ data: Data) throws -> [Entry] {
        try JSONDecoder().decode([FailableDecodable<Entry>].self, from: data).compactMap(\.base).filter { !$0.names.isEmpty && !$0.version.isEmpty }
    }
    static func match(_ bundle: App.Bundle, entries: [Entry]) -> Entry? {
        let matches = entries.filter { entry in
            // The exact identifier is a hash lookup and rules out nearly every entry before names are compared.
            entry.bundleIdentifiers.contains(bundle.bundleIdentifier) && entry.names.contains { $0.caseInsensitiveCompare(bundle.fileURL.lastPathComponent) == .orderedSame }
        }
        return matches.count == 1 ? matches[0] : nil
    }
    func updateInfo(for bundle: App.Bundle, handler: @escaping (Result<Entry?, Error>) -> Void) {
        queue.async {
            let lookup = {
                if let error = self.loadError { handler(.failure(error)) }
                else if self.exclusions.contains(bundle.bundleIdentifier) { handler(.success(nil)) }
                else { handler(.success(Self.match(bundle, entries: self.entries))) }
            }
            if self.pending != nil { self.pending?.append(lookup) } else { lookup() }
        }
    }
    private func load(cacheDirectory: URL, fetch: Fetch) {
        let cache = UpdateRepositoryCache(directory: cacheDirectory)
        let saved = cache.read()
        if let saved, cache.isFresh { entries = saved.entries; complete(); return }
        // Revalidation is explicit, so a shared URL cache must not answer in place of the server.
        var request = URLRequest(url: Self.catalogURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30)
        if let tag = saved?.entityTag { request.setValue(tag, forHTTPHeaderField: "If-None-Match") }
        fetch(request) { data, response, error in
            self.queue.async {
                do {
                    if let saved, saved.entityTag != nil, error == nil, NetworkPolicy.isNotModified(response) {
                        self.entries = saved.entries
                        cache.renew()
                    } else {
                        let data = try NetworkPolicy.validate(data: data, response: response, error: error, maximumBytes: Self.maximumCatalogBytes)
                        self.entries = try Self.parse(data)
                        cache.write(self.entries, entityTag: (response as? HTTPURLResponse)?.value(forHTTPHeaderField: "ETag"))
                    }
                } catch {
                    self.loadError = error
                    Logger(subsystem: "fr.squamifer.Update", category: "network").error("catalog.failed code=\((error as NSError).code)")
                }
                self.complete()
            }
        }
    }
    private func complete() {
        let callbacks = pending ?? []
        pending = nil
        callbacks.forEach { $0() }
    }
}
