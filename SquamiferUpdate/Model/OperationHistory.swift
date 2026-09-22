// Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
import Foundation
import os

enum HistoryOutcome: String, Codable {
    case running, succeeded, failed, cancelled, interrupted, externalRequested
    var label: String { NSLocalizedString("History_" + rawValue, comment: "Local operation outcome") }
}

struct HistoryEntry: Codable, Equatable, Identifiable {
    let id: UUID
    let date: Date
    var finishedAt: Date?
    let appName: String
    let bundleIdentifier: String
    let oldVersion: String
    let targetVersion: String
    let provider: String
    var outcome: HistoryOutcome
    var error: String?

    static func version(_ value: Version?) -> String {
        guard let value else { return "—" }
        if let number = value.versionNumber, let build = value.buildNumber, build != number { return "\(number) (\(build))" }
        return value.versionNumber ?? value.buildNumber ?? "—"
    }
}

/// Bounded, atomic local journal. Disk work is confined to a utility queue.
final class OperationHistory: @unchecked Sendable {
    static let shared = OperationHistory()
    static let didChange = Notification.Name("fr.squamifer.Update.historyChanged")
    private let queue = DispatchQueue(label: "fr.squamifer.Update.history", qos: .utility)
    private let file: URL
    private let limit: Int
    private var entries: [HistoryEntry] = []
    private var failure: String?
    init(file: URL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("fr.squamifer.Update/history.json"), limit: Int = 1000) {
        self.file = file; self.limit = max(1, limit)
        queue.async { self.load() }
    }
    func snapshot(_ completion: @escaping ([HistoryEntry], String?) -> Void) {
        queue.async { let entries = self.entries, failure = self.failure; DispatchQueue.main.async { completion(entries, failure) } }
    }
    func read() async -> [HistoryEntry] { await withCheckedContinuation { continuation in queue.async { continuation.resume(returning: self.entries) } } }
    /// Called on an OperationQueue prerequisite, never on main, before any installer starts.
    func beginAndWait(_ entry: HistoryEntry) throws {
        try queue.sync {
            entries.insert(entry, at: 0); trim()
            do { try persist(); changed() }
            catch { failure = NSLocalizedString("HistoryWriteError", comment: "History cannot be saved"); changed(); throw error }
        }
    }
    func append(_ entry: HistoryEntry) {
        queue.async { self.entries.insert(entry, at: 0); self.trim(); self.save() }
    }
    func finish(id: UUID, outcome: HistoryOutcome, error: Error?) {
        queue.async {
            guard let index = self.entries.firstIndex(where: { $0.id == id }), self.entries[index].outcome == .running else { return }
            self.entries[index].finishedAt = Date(); self.entries[index].outcome = outcome
            self.entries[index].error = error.map { DiagnosticRedaction.clean($0.localizedDescription) }
            self.trim()
            self.save()
        }
    }
    private func trim() {
        // Preserve unfinished operations even when the bounded terminal journal rolls over.
        let running = entries.filter { $0.outcome == .running }
        let terminal = entries.filter { $0.outcome != .running }.prefix(limit)
        entries = (running + terminal).sorted { $0.date > $1.date }
    }
    private func load() {
        guard FileManager.default.fileExists(atPath: file.path) else { return }
        do {
            let values = try file.resourceValues(forKeys: [.fileSizeKey, .isSymbolicLinkKey])
            guard values.isSymbolicLink != true, (values.fileSize ?? 0) <= 4_000_000 else { throw CocoaError(.fileReadCorruptFile) }
            entries = try JSONDecoder().decode([HistoryEntry].self, from: Data(contentsOf: file))
            let interrupted = entries.contains { $0.outcome == .running }
            for index in entries.indices where entries[index].outcome == .running {
                entries[index].outcome = .interrupted; entries[index].finishedAt = Date()
            }
            trim()
            if interrupted { try persist() }
        } catch {
            failure = NSLocalizedString("HistoryReadError", comment: "History unreadable; original retained")
            // Preserve the unreadable original. It is never silently overwritten.
            do { try FileManager.default.moveItem(at: file, to: file.deletingLastPathComponent().appendingPathComponent("history-unreadable-\(UUID().uuidString).json")) }
            catch { failure = NSLocalizedString("HistoryWriteError", comment: "History cannot be saved") }
        }
        changed()
    }
    private func persist() throws {
        let parent = file.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        if (try? file.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == true { throw CocoaError(.fileWriteInvalidFileName) }
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(entries).write(to: file, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
    }
    private func save() {
        do { try persist() }
        catch {
            failure = NSLocalizedString("HistoryWriteError", comment: "History cannot be saved")
            Logger(subsystem: "fr.squamifer.Update", category: "updater").error("history.write.failed")
        }
        changed()
    }
    private func changed() { DispatchQueue.main.async { NotificationCenter.default.post(name: Self.didChange, object: self) } }
}

enum DiagnosticRedaction {
    static func clean(_ text: String) -> String {
        var output = String(text.prefix(4096)).replacingOccurrences(of: FileManager.default.homeDirectoryForCurrentUser.path, with: "~")
        for pattern in ["(?im)(?:proxy-)?authorization\\s*[:=]\\s*[^\\r\\n]+", "(?i)(https?://)[^\\s/@]+:[^\\s/@]+@", "(?i)(token|password|secret|api[_-]?key)\\s*[:=]\\s*[^\\s&]+", "[?][^\\s]+"] {
            output = output.replacingOccurrences(of: pattern, with: "[redacted]", options: .regularExpression)
        }
        return output
    }
}
