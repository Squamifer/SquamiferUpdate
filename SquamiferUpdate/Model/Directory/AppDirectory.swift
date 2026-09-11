//
//  DirectoryObserver.swift
//  Latest
//
//  Created by Max Langer on 02.01.18.
//  Copyright © 2018 Max Langer. All rights reserved.
//

// Modified for Squamifer Update, 2026-09-11. Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.

import Foundation
import os

/// All directory state lives on its serial collection queue.
final class AppDirectory {
    let url: URL
    private let queue = DispatchQueue(label: "fr.squamifer.Update.scanner.directory", qos: .utility)
    private var storedBundles: [App.Bundle] = []
    private var listener: DispatchSourceFileSystemObject?
    private let handler: () -> Void
    var bundles: [App.Bundle] { queue.sync { storedBundles } }

    init(url: URL, updateHandler: @escaping () -> Void) {
        self.url = url
        self.handler = updateHandler
        let descriptor = open(url.path, O_EVTONLY | O_CLOEXEC)
        if descriptor >= 0 {
            let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: descriptor, eventMask: [.write, .rename, .delete], queue: queue)
            source.setEventHandler { [weak self] in self?.collect() }
            source.setCancelHandler { close(descriptor) }
            listener = source
            source.activate()
        } else {
            Logger(subsystem: "fr.squamifer.Update", category: "scanner").error("scanner.directory.open_failed errno=\(errno)")
        }
        queue.async { [weak self] in self?.collect() }
    }
    deinit { listener?.cancel() }
    private func collect() {
        storedBundles = BundleCollector.collectBundles(at: url)
        // Never invoke the owner while holding the directory executor.
        DispatchQueue.global(qos: .utility).async(execute: handler)
    }
}
