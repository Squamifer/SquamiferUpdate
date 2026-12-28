//
//  DirectoryObserver.swift
//  Latest
//
//  Created by Max Langer on 02.01.18.
//  Copyright © 2018 Max Langer. All rights reserved.
//

// Modified for Squamifer Update, 2026-12-28. Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.

import CoreServices
import Foundation
import os

/// All directory state lives on its serial collection queue.
final class AppDirectory {
    let url: URL
    private let queue = DispatchQueue(label: "fr.squamifer.Update.scanner.directory", qos: .utility)
    private var storedBundles: [App.Bundle] = []
    private var hasCollected = false
    private var stream: FSEventStreamRef?
    private let handler: () -> Void
    var bundles: [App.Bundle] { queue.sync { storedBundles } }

    init(url: URL, updateHandler: @escaping () -> Void) {
        self.url = url
        self.handler = updateHandler
        // Start watching before the first scan so nothing is missed in between.
        startMonitoring()
        queue.async { [weak self] in self?.collect() }
    }
    deinit {
        guard let stream else { return }
        FSEventStreamStop(stream); FSEventStreamInvalidate(stream); FSEventStreamRelease(stream)
    }

    // MARK: - Collection

    private func collect() {
        let bundles = BundleCollector.collectBundles(at: url)
        // The first scan always reports back: the initial check waits for it, even for an empty folder.
        let changed = !hasCollected || Self.fingerprint(bundles) != Self.fingerprint(storedBundles)
        hasCollected = true
        storedBundles = bundles
        guard changed else { return }
        // Never invoke the owner while holding the directory executor.
        DispatchQueue.global(qos: .utility).async(execute: handler)
    }
    private struct Fingerprint: Equatable {
        let name: String, bundleIdentifier: String, versionNumber: String?, buildNumber: String?, modified: Date, source: App.Source
    }
    private static func fingerprint(_ bundles: [App.Bundle]) -> [URL: Fingerprint] {
        Dictionary(bundles.map { ($0.identifier, Fingerprint(name: $0.name, bundleIdentifier: $0.bundleIdentifier, versionNumber: $0.version.versionNumber, buildNumber: $0.version.buildNumber, modified: $0.modificationDate, source: $0.source)) }, uniquingKeysWith: { $1 })
    }

    // MARK: - Monitoring

    /// Owned by the event stream, which can outlive this object by one callback.
    private final class EventReceiver {
        let root: String
        let action: () -> Void
        init(root: String, action: @escaping () -> Void) { self.root = root; self.action = action }
    }

    private func startMonitoring() {
        // Events carry physical paths, for example /private/var instead of /var.
        let root = realpath(url.path, nil).map { path in defer { free(path) }; return String(cString: path) } ?? url.path
        let receiver = EventReceiver(root: root) { [weak self] in self?.collect() }
        var context = FSEventStreamContext(version: 0, info: Unmanaged.passUnretained(receiver).toOpaque(),
            retain: { info in info.map { UnsafeRawPointer(Unmanaged<EventReceiver>.fromOpaque($0).retain().toOpaque()) } },
            release: { info in if let info { Unmanaged<EventReceiver>.fromOpaque(info).release() } }, copyDescription: nil)
        let callback: FSEventStreamCallback = { _, info, count, paths, flags, _ in
            guard let info else { return }
            let receiver = Unmanaged<EventReceiver>.fromOpaque(info).takeUnretainedValue()
            let paths = unsafeBitCast(paths, to: NSArray.self) as? [String] ?? []
            let isRelevant = paths.count != count || (0..<count).contains { AppDirectory.affectsInventory(paths[$0], root: receiver.root, flags: flags[$0]) }
            if isRelevant { receiver.action() }
        }
        // Subfolders are included. The first change is delivered at once, the following ones are grouped.
        let flags = FSEventStreamCreateFlags(kFSEventStreamCreateFlagUseCFTypes | kFSEventStreamCreateFlagNoDefer | kFSEventStreamCreateFlagWatchRoot)
        guard let stream = FSEventStreamCreate(nil, callback, &context, [root] as CFArray, FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 0.5, flags) else { return logFailure() }
        FSEventStreamSetDispatchQueue(stream, queue)
        guard FSEventStreamStart(stream) else {
            FSEventStreamInvalidate(stream); FSEventStreamRelease(stream)
            return logFailure()
        }
        self.stream = stream
    }
    private func logFailure() {
        Logger(subsystem: "fr.squamifer.Update", category: "scanner").error("scanner.directory.monitor_failed")
    }

    /// Applications write inside their own bundle all the time. Only its top level and `Contents`, home of
    /// Info.plist and the App Store receipt, can change what the scanner reads.
    static func affectsInventory(_ path: String, root: String, flags: FSEventStreamEventFlags = 0) -> Bool {
        let rescan = kFSEventStreamEventFlagMustScanSubDirs | kFSEventStreamEventFlagUserDropped | kFSEventStreamEventFlagKernelDropped | kFSEventStreamEventFlagRootChanged
        guard flags & FSEventStreamEventFlags(rescan) == 0, path.hasPrefix(root) else { return true }
        let components = path.dropFirst(root.count).split(separator: "/")
        // BundleCollector skips this folder too.
        if components.contains("Setapp") { return false }
        // Same limit as the scan: a folder counts only if its own entries are within reach.
        guard let app = components.firstIndex(where: { $0.lowercased().hasSuffix(".app") }) else { return components.count < BundleCollector.maximumDepth }
        guard app < BundleCollector.maximumDepth else { return false }
        let inside = components[components.index(after: app)...]
        return inside.isEmpty || (inside.count == 1 && inside.first == "Contents")
    }
}
