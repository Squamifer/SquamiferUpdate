//
//  UpdateRepository.swift
//  Latest
//
//  Created by Max Langer on 01.10.23.
//  Copyright © 2023 Max Langer. All rights reserved.
//

// Modified for Squamifer Update, 2026-09-11. Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
import Foundation
import os

/// Serialized catalog loading. Association is never proof of Homebrew ownership.
final class UpdateRepository {
    private let queue = DispatchQueue(label: "fr.squamifer.Update.repository", qos: .utility)
    private var entries: [Entry] = []
    private var loadError: Error?
    private var pending: [() -> Void]? = []
    private var exclusions: Set<String> = []
    static let catalogURL = URL(string: "https://formulae.brew.sh/api/cask.json")!
    init(data: Data, exclusions: Set<String> = []) {
        self.exclusions = exclusions
        do { entries = try Self.parse(data) } catch { loadError = error }
        pending = nil
    }
    private init() {
        if let url = Bundle.main.url(forResource: "ExcludedAppIdentifiers", withExtension: "plist"),
           let data = try? Data(contentsOf: url),
           let values = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String] { exclusions = Set(values) }
    }
    static func newRepository() -> UpdateRepository {
        let repository = UpdateRepository()
        repository.queue.async { repository.load() }
        return repository
    }
    static func parse(_ data: Data) throws -> [Entry] {
        try JSONDecoder().decode([FailableDecodable<Entry>].self, from: data).compactMap(\.base).filter { !$0.names.isEmpty && !$0.version.isEmpty }
    }
    static func match(_ bundle: App.Bundle, entries: [Entry]) -> Entry? {
        let matches = entries.filter { entry in
            entry.names.contains { $0.caseInsensitiveCompare(bundle.fileURL.lastPathComponent) == .orderedSame } && entry.bundleIdentifiers.contains(bundle.bundleIdentifier)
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
    private var cacheURL: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("fr.squamifer.Update/RepositoryCache.json")
    }
    private func load() {
        let cache = cacheURL
        if let date = try? cache.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
           Date().timeIntervalSince(date) >= 0, Date().timeIntervalSince(date) < 3600,
           let data = try? Data(contentsOf: cache), let parsed = try? Self.parse(data), !parsed.isEmpty {
            entries = parsed; complete(); return
        }
        URLSession.shared.dataTask(with: URLRequest(url: Self.catalogURL, timeoutInterval: 30)) { data, response, error in
            self.queue.async {
                do {
                    let data = try NetworkPolicy.validate(data: data, response: response, error: error)
                    self.entries = try Self.parse(data)
                    try? FileManager.default.createDirectory(at: cache.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try? data.write(to: cache, options: .atomic)
                } catch {
                    self.loadError = error
                    Logger(subsystem: "fr.squamifer.Update", category: "network").error("catalog.failed code=\((error as NSError).code)")
                }
                self.complete()
            }
        }.resume()
    }
    private func complete() {
        let callbacks = pending ?? []
        pending = nil
        callbacks.forEach { $0() }
    }
}
