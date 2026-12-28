//
//  BundleCollector.swift
//  Latest
//
//  Created by Max Langer on 07.03.24.
//  Copyright © 2024 Max Langer. All rights reserved.
//

// Modified for Squamifer Update, 2026-12-28. Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.

import Foundation

/// Reads fresh on-disk metadata without private CFBundle cache flushing.
enum BundleCollector {
    /// Deepest level searched below an application folder. Unity installs its editors at level 5; past that, development
    /// tools keep tens of thousands of support files and unusable application templates.
    static let maximumDepth = 6

    static func collectBundles(at url: URL) -> [App.Bundle] {
        let enumerator = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles, .skipsPackageDescendants])
        var results: [URL: App.Bundle] = [:]
        while let candidate = enumerator?.nextObject() as? URL {
            if candidate.lastPathComponent == "Setapp" { enumerator?.skipDescendants(); continue }
            if let enumerator, enumerator.level >= maximumDepth { enumerator.skipDescendants() }
            if let bundle = bundle(forAppAt: candidate) { results[bundle.identifier] = bundle }
        }
        return Array(results.values)
    }

    static func bundle(forAppAt input: URL) -> App.Bundle? {
        guard input.isFileURL, input.pathExtension.lowercased() == "app" else { return nil }
        let url = input.standardizedFileURL.resolvingSymlinksInPath()
        let plist = url.appendingPathComponent("Contents/Info.plist")
        guard let size = try? plist.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= 2_097_152,
              let data = try? Data(contentsOf: plist),
              let info = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let identifier = info["CFBundleIdentifier"] as? String, !identifier.isEmpty,
              info["CFBundlePackageType"] as? String == "APPL" else { return nil }
        // Isolate both the running manager and upstream's own self-update infrastructure.
        guard identifier != "fr.squamifer.Update", identifier != "com.max-langer.Latest",
              !identifier.hasPrefix("com.apple.Safari.WebApp") else { return nil }
        let short = (info["CFBundleShortVersionString"] as? String).flatMap { VersionParser.parse(versionNumber: $0) }
        let build = (info["CFBundleVersion"] as? String).flatMap { VersionParser.parse(buildNumber: $0) }
        let version = Version(versionNumber: short, buildNumber: build)
        guard !version.isEmpty else { return nil }
        let name = (info["CFBundleDisplayName"] as? String) ?? (info["CFBundleName"] as? String) ?? url.deletingPathExtension().lastPathComponent
        let source = UpdateCheckCoordinator.source(forAppAt: url) ?? .none
        return App.Bundle(version: version, name: name, bundleIdentifier: identifier, fileURL: url, source: source)
    }
}
