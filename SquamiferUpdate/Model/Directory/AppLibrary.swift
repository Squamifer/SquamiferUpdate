//
//  AppLibrary.swift
//  Latest
//
//  Created by Max Langer on 08.01.22.
//  Copyright © 2022 Max Langer. All rights reserved.
//

// Modified for Squamifer Update, 2026-09-11. Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.

import Foundation

/// Serial ownership and non-blocking coalescing of directory events.
final class AppLibrary {
    typealias UpdateHandler = ([App.Bundle]) -> Void
    let updateHandler: UpdateHandler
    private let queue = DispatchQueue(label: "fr.squamifer.Update.scanner.library", qos: .utility)
    private var directories: [URL: AppDirectory] = [:]
    private var pending: DispatchWorkItem?
    private lazy var directoryStore = AppDirectoryStore { [weak self] in self?.startQuery() }
    var bundles: [App.Bundle] { queue.sync { snapshot() } }

    init(handler: @escaping UpdateHandler) { updateHandler = handler }
    deinit { pending?.cancel() }
    func startQuery() {
        queue.async { [weak self] in
            guard let self else { return }
            let urls = Set(self.directoryStore.URLs.map { $0.standardizedFileURL.resolvingSymlinksInPath() })
            self.directories = self.directories.filter { urls.contains($0.key) }
            for url in urls where self.directories[url] == nil && self.directoryStore.isReachable(url) {
                self.directories[url] = AppDirectory(url: url) { [weak self] in self?.schedule() }
            }
            self.schedule()
        }
    }
    private func snapshot() -> [App.Bundle] {
        var unique: [URL: App.Bundle] = [:]
        directories.values.flatMap { $0.bundles }.forEach { unique[$0.identifier] = $0 }
        return Array(unique.values)
    }
    private func schedule() {
        queue.async { [weak self] in
            guard let self else { return }
            self.pending?.cancel()
            let work = DispatchWorkItem { [weak self] in
                guard let self else { return }
                self.updateHandler(self.snapshot())
            }
            self.pending = work
            self.queue.asyncAfter(deadline: .now() + .milliseconds(250), execute: work)
        }
    }
}
