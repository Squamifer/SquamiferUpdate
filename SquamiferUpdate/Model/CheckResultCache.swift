// Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
import Foundation

/// Display-only snapshots. Installer closures, URLs and trust decisions never survive a launch.
final class CheckResultCache {
    struct Entry: Codable {
        let path: String
        let identifier: String
        let installed: [String?]
        let modified: Date
        let source: String
        let resultSource: String?
        let remote: [String?]
        let minimumOS: [Int]?
        let checked: Date
    }
    private let url: URL
    private let queue = DispatchQueue(label: "fr.squamifer.Update.result-cache", qos: .utility)
    private var entries: [String: Entry] = [:]
    private var pending: DispatchWorkItem?
    static let maximumAge: TimeInterval = 7 * 86_400

    init(url: URL) {
        self.url = url
        // Read once on the cache queue; the scanner, never the UI, requests the first snapshot.
        queue.async {
            guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= 2_097_152,
                  let data = try? Data(contentsOf: url), let decoded = try? JSONDecoder().decode([String: Entry].self, from: data),
                  decoded.count <= 2_000 else { return }
            self.entries = decoded
        }
    }
    static func production() -> CheckResultCache {
        let root = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        return CheckResultCache(url: root.appendingPathComponent("fr.squamifer.Update/CheckResults-v1.json"))
    }
    func preview(for bundle: App.Bundle, now: Date = Date()) -> (App.Update, Date)? {
        queue.sync {
            guard let entry = entries[bundle.identifier.path], entry.path == bundle.fileURL.path,
                  entry.identifier == bundle.bundleIdentifier, entry.installed == [bundle.version.versionNumber, bundle.version.buildNumber],
                  entry.modified == bundle.modificationDate, entry.source == bundle.source.rawValue,
                  let resultSource = App.Source(rawValue: entry.resultSource ?? entry.source),
                  entry.remote.count == 2, entry.remote.compactMap({ $0 }).allSatisfy({ $0.count <= 256 }),
                  now.timeIntervalSince(entry.checked) >= 0, now.timeIntervalSince(entry.checked) < Self.maximumAge else { return nil }
            let version = Version(versionNumber: entry.remote[0], buildNumber: entry.remote[1])
            guard !version.isEmpty else { return nil }
            var minimum: OperatingSystemVersion?
            if let parts = entry.minimumOS {
                guard parts.count == 3, parts.allSatisfy({ (0...999).contains($0) }) else { return nil }
                minimum = OperatingSystemVersion(majorVersion: parts[0], minorVersion: parts[1], patchVersion: parts[2])
            }
            return (App.Update(app: bundle, remoteVersion: version, minimumOSVersion: minimum, source: resultSource,
                               date: nil, releaseNotes: nil, updateAction: .checkOnly), entry.checked)
        }
    }
    func record(_ update: App.Update, checked: Date) {
        let bundle = update.app
        let entry = Entry(path: bundle.fileURL.path, identifier: bundle.bundleIdentifier,
                          installed: [bundle.version.versionNumber, bundle.version.buildNumber], modified: bundle.modificationDate,
                          source: bundle.source.rawValue, resultSource: update.source.rawValue, remote: [update.remoteVersion.versionNumber, update.remoteVersion.buildNumber],
                          minimumOS: update.minimumOSVersion.map { [$0.majorVersion, $0.minorVersion, $0.patchVersion] }, checked: checked)
        queue.async { [self] in
            self.entries[entry.path] = entry
            self.entries = self.entries.filter { checked.timeIntervalSince($0.value.checked) < Self.maximumAge }
            if self.entries.count > 2_000 {
                self.entries = Dictionary(uniqueKeysWithValues: self.entries.sorted { $0.value.checked > $1.value.checked }.prefix(2_000).map { ($0.key, $0.value) })
            }
            self.pending?.cancel()
            let work = DispatchWorkItem { [weak self] in self?.write() }
            self.pending = work
            self.queue.asyncAfter(deadline: .now() + 1, execute: work)
        }
    }
    func flush() { queue.sync { pending?.cancel(); write() } }
    private func write() {
        guard let data = try? JSONEncoder().encode(entries), data.count <= 2_097_152 else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
    }
}
