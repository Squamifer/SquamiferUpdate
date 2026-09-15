//
//  UpdateQueue.swift
//  Latest
//
//  Created by Max Langer on 01.07.19.
//  Copyright © 2019 Max Langer. All rights reserved.
//

// Modified for Squamifer Update, 2026-09-11. Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.

import Foundation

/// Retains terminal errors after an Operation leaves the system queue.
final class UpdateQueue: OperationQueue, @unchecked Sendable {
    static let shared = UpdateQueue()
    static let didChange = Notification.Name("fr.squamifer.Update.queueChanged")
    private let lock = NSRecursiveLock()
    private var active: [URL: UpdateOperation] = [:]
    private var generations: [URL: UUID] = [:]
    private var states: [URL: UpdateOperation.ProgressState] = [:]
    private var observers: [URL: [NSObject: ObserverHandler]] = [:]
    private let history: OperationHistory?
    typealias ProgressHandler = (URL, UpdateOperation.ProgressState) -> Void
    typealias ObserverHandler = (UpdateOperation.ProgressState) -> Void
    override convenience init() { self.init(history: .shared) }
    init(history: OperationHistory?) { self.history = history; super.init(); maxConcurrentOperationCount = 3; name = "fr.squamifer.Update.queue" }
    func cancelUpdate(for identifier: URL) { lock.withLock { active[identifier] }?.cancel() }
    func contains(_ identifier: URL) -> Bool { lock.withLock { active[identifier]?.isFinished == false } }
    func state(for identifier: URL) -> UpdateOperation.ProgressState { lock.withLock { states[identifier] ?? .none } }
    var failedIdentifiers: Set<URL> { lock.withLock { Set(states.compactMap { if case .error = $0.value { $0.key } else { nil } }) } }
    override func addOperation(_ op: Operation) {
        guard let operation = op as? UpdateOperation else { return }
        lock.lock()
        // Operation completion callbacks can lag behind isFinished. Admit a retry immediately;
        // the generation and identity guards below prevent the old completion from replacing it.
        guard active[operation.appIdentifier]?.isFinished != false else { lock.unlock(); return }
        if operation.provider == .homebrew {
            active.values.filter { $0.provider == .homebrew }.forEach { operation.addDependency($0) }
        }
        let generation = UUID()
        let historyID = UUID()
        var preparation: Operation?
        if let history, operation.provider != .none {
            let entry = HistoryEntry(id: historyID, date: Date(), appName: operation.appIdentifier.deletingPathExtension().lastPathComponent, bundleIdentifier: operation.bundleIdentifier,
                oldVersion: HistoryEntry.version(operation.originalVersion), targetVersion: HistoryEntry.version(operation.expectedVersion), provider: String(describing: operation.provider), outcome: .running)
            let journal = BlockOperation { [weak operation] in
                do { try history.beginAndWait(entry) }
                catch { operation?.cancel(); operation?.finish(with: error) }
            }
            operation.addDependency(journal)
            preparation = journal
        }
        generations[operation.appIdentifier] = generation
        active[operation.appIdentifier] = operation
        states[operation.appIdentifier] = .pending
        operation.progressHandler = { [weak self] id, state in self?.publish(state, for: id, generation: generation) }
        let completion = operation.completionBlock
        operation.completionBlock = { [weak self, weak operation] in
            completion?()
            guard let self, let operation else { return }
            self.history?.finish(id: historyID, outcome: operation.error != nil ? .failed : (operation.isCancelled ? .cancelled : .succeeded), error: operation.error)
            let state = operation.progressState
            self.lock.withLock {
                guard self.active[operation.appIdentifier] === operation else { return }
                self.publish(state, for: operation.appIdentifier, generation: generation)
                self.active.removeValue(forKey: operation.appIdentifier)
            }
        }
        // Install callbacks before starting, under one admission lock.
        publish(.pending, for: operation.appIdentifier, generation: generation)
        if let preparation { super.addOperation(preparation) }
        super.addOperation(operation)
        lock.unlock()
    }
    func addObserver(_ observer: NSObject, to identifier: URL, handler: @escaping ObserverHandler) {
        lock.withLock { observers[identifier, default: [:]][observer] = handler }
        let value = state(for: identifier)
        DispatchQueue.main.async { handler(value) }
    }
    func removeObserver(_ observer: NSObject, for identifier: URL) { lock.withLock { _ = observers[identifier]?.removeValue(forKey: observer) } }
    private func publish(_ state: UpdateOperation.ProgressState, for identifier: URL, generation: UUID) {
        let accepted = lock.withLock {
            guard generations[identifier] == generation else { return false }
            states[identifier] = state
            return true
        }
        guard accepted else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            let (current, handlers) = self.lock.withLock { (self.states[identifier] ?? .none, Array(self.observers[identifier]?.values ?? [:].values)) }
            handlers.forEach { $0(current) }
            switch current {
            case .none, .pending, .error: NotificationCenter.default.post(name: Self.didChange, object: self)
            default: break
            }
        }
    }
}
