//
//  UpdateOperation.swift
//  Latest
//
//  Created by Max Langer on 01.07.19.
//  Copyright © 2019 Max Langer. All rights reserved.
//

// Modified for Squamifer Update, 2026-09-11. Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.

import Foundation
import os

class UpdateOperation: StatefulOperation, @unchecked Sendable {
    enum ProgressState {
        case none, pending, initializing
        case downloading(loadedSize: Int64, totalSize: Int64)
        case extracting(progress: Double)
        case installing, validating
        case error(Error)
        case cancelling
    }
    let bundleIdentifier: String
    let appIdentifier: App.Bundle.Identifier
    var expectedVersion: Version?
    var expectedTeamIdentifier: String?
    var provider: App.Source = .none
    var originalVersion: Version?
    private(set) var validatedBundle: App.Bundle?
    private var validationStarted = false
    private var validationCompleted = false
    private let progressLock = NSLock()
    private var storedState: ProgressState = .pending
    private var generation = 0
    var progressHandler: UpdateQueue.ProgressHandler?
    var progressState: ProgressState {
        get { progressLock.withLock { storedState } }
        set {
            guard !isFinished else { return }
            let token = progressLock.withLock {
                storedState = newValue
                generation += 1
                return generation
            }
            DispatchQueue.main.async { [weak self] in
                guard let self, self.progressLock.withLock({ self.generation == token }) else { return }
                self.progressHandler?(self.appIdentifier, newValue)
            }
        }
    }
    init(bundleIdentifier: String, appIdentifier: App.Bundle.Identifier) {
        self.bundleIdentifier = bundleIdentifier
        self.appIdentifier = appIdentifier
        super.init()
    }
    override func execute() { progressState = .initializing }
    override func cancel() {
        guard !isFinished else { return }
        super.cancel()
        progressState = .cancelling
    }
    override func finish() {
        guard Thread.isMainThread else { DispatchQueue.main.async { self.finish() }; return }
        guard !isFinished else { return }
        if validationStarted && !validationCompleted && error == nil && !isCancelled { return }
        if error == nil, !isCancelled, let expectedVersion, !validationStarted {
            validationStarted = true
            progressState = .validating
            DispatchQueue.global(qos: .utility).async {
                do {
                    let bundle = try InstallationValidator.validate(at: self.appIdentifier, bundleIdentifier: self.bundleIdentifier, version: expectedVersion, teamIdentifier: self.expectedTeamIdentifier)
                    DispatchQueue.main.async {
                        self.validationCompleted = true
                        guard !self.isFinished, self.error == nil, !self.isCancelled else { self.finish(); return }
                        self.validatedBundle = bundle
                        NotificationCenter.default.post(name: .squamiferDidValidateInstallation, object: bundle)
                        self.finish()
                    }
                } catch {
                    DispatchQueue.main.async { self.validationCompleted = true; self.finish(with: error) }
                }
            }
            return
        }
        progressState = error.map { .error($0) } ?? .none
        Logger(subsystem: "fr.squamifer.Update", category: "updater").notice("operation.finish failed=\(self.error != nil) cancelled=\(self.isCancelled)")
        super.finish()
    }
}

extension Notification.Name {
    static let squamiferDidValidateInstallation = Notification.Name("fr.squamifer.Update.didValidateInstallation")
}
