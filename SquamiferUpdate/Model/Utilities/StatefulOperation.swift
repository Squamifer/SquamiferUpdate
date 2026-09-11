//
//  StatefulOperation.swift
//  Latest
//
//  Created by Max Langer on 01.07.19.
//  Copyright © 2019 Max Langer. All rights reserved.
//

// Modified for Squamifer Update, 2026-09-11. Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.

import Foundation

/// A real asynchronous Operation with serialized, monotonic KVO state.
class StatefulOperation: Operation, @unchecked Sendable {
    private let lock = NSRecursiveLock()
    private var storedExecuting = false
    private var storedFinished = false
    private var storedError: Error?
    override var isAsynchronous: Bool { true }
    override var isExecuting: Bool { lock.withLock { storedExecuting } }
    override var isFinished: Bool { lock.withLock { storedFinished } }
    var error: Error? { lock.withLock { storedError } }

    override final func start() {
        lock.lock()
        guard !storedFinished, !storedExecuting else { lock.unlock(); return }
        if isCancelled || storedError != nil { lock.unlock(); finish(); return }
        willChangeValue(forKey: "isExecuting")
        storedExecuting = true
        didChangeValue(forKey: "isExecuting")
        lock.unlock()
        execute()
    }
    func execute() { preconditionFailure("Subclass must implement execute") }
    func finish() {
        lock.withLock {
            guard !storedFinished else { return }
            willChangeValue(forKey: "isFinished")
            if storedExecuting { willChangeValue(forKey: "isExecuting") }
            let wasExecuting = storedExecuting
            storedExecuting = false
            storedFinished = true
            if wasExecuting { didChangeValue(forKey: "isExecuting") }
            didChangeValue(forKey: "isFinished")
        }
    }
    func finish(with error: Error) {
        lock.withLock {
            guard !storedFinished else { return }
            if storedError == nil { storedError = error }
        }
        finish()
    }
}

extension NSLock {
    func withCriticalScope<T>(block: () -> T) -> T { withLock(block) }
}
