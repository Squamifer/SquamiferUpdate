// Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
import Foundation
import Darwin

struct CommandResult {
    let stdout: Data
    let stderr: Data
    let exitStatus: Int32
}

/// Runs one executable with separate arguments. Both pipes are drained concurrently off-main.
final class CommandRunner: @unchecked Sendable {
    private let lock = NSLock()
    private var process: Process?
    private var cancelled = false
    private var timedOut = false
    private var completed = false
    private var started = false

    func run(executable: URL, arguments: [String], environment: [String: String], timeout: TimeInterval = 30,
             output: @escaping @Sendable (Data, Bool) -> Void = { _, _ in }) async throws -> CommandResult {
        try await withTaskCancellationHandler(operation: {
            try Task.checkCancellation()
            return try await withCheckedThrowingContinuation { continuation in
                DispatchQueue.global(qos: .utility).async { [self] in
                    let child = Process()
                    child.executableURL = executable
                    child.arguments = arguments
                    child.environment = environment
                    child.standardInput = FileHandle.nullDevice
                    let stdout = Pipe(), stderr = Pipe()
                    child.standardOutput = stdout; child.standardError = stderr
                    let out = CommandBuffer(), err = CommandBuffer()
                    let readers = DispatchGroup()
                    self.lock.lock()
                    guard !self.cancelled else { self.lock.unlock(); continuation.resume(throwing: CancellationError()); return }
                    guard !self.started else { self.lock.unlock(); continuation.resume(throwing: CocoaError(.executableLoad)); return }
                    self.started = true
                    self.process = child
                    do { try child.run() } catch {
                        self.process = nil; self.completed = true; self.lock.unlock()
                        continuation.resume(throwing: error); return
                    }
                    self.lock.unlock()
                    for (pipe, buffer, isError) in [(stdout, out, false), (stderr, err, true)] {
                        readers.enter()
                        DispatchQueue.global(qos: .utility).async {
                            defer { try? pipe.fileHandleForReading.close(); readers.leave() }
                            var descriptor = pollfd(fd: pipe.fileHandleForReading.fileDescriptor, events: Int16(POLLIN), revents: 0)
                            while true {
                                let ready = poll(&descriptor, 1, 100)
                                if ready < 0 { if errno == EINTR { continue }; break }
                                if ready == 0 { if !child.isRunning { break }; continue }
                                guard let data = try? pipe.fileHandleForReading.read(upToCount: 16_384), !data.isEmpty else { break }
                                buffer.append(data); output(data, isError)
                            }
                        }
                    }
                    let timeoutWork = DispatchWorkItem { [weak self] in self?.cancel(timeout: true) }
                    DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + timeout, execute: timeoutWork)
                    // Blocking only this utility worker; never a UI or actor executor.
                    child.waitUntilExit()
                    readers.wait()
                    timeoutWork.cancel()
                    let (cancelled, timedOut) = self.lock.withLock {
                        self.completed = true; self.process = nil
                        return (self.cancelled, self.timedOut)
                    }
                    if timedOut { continuation.resume(throwing: URLError(.timedOut)) }
                    else if cancelled { continuation.resume(throwing: CancellationError()) }
                    else if out.overflow || err.overflow { continuation.resume(throwing: URLError(.dataLengthExceedsMaximum)) }
                    else { continuation.resume(returning: CommandResult(stdout: out.data, stderr: err.data, exitStatus: child.terminationStatus)) }
                }
            }
        }, onCancel: { self.cancel() })
    }

    func cancel(timeout: Bool = false) {
        let child: Process? = lock.withLock {
            guard !completed else { return nil }
            cancelled = true; timedOut = timedOut || timeout
            return process
        }
        guard let child, child.isRunning else { return }
        child.interrupt()
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 2) {
            if child.isRunning { child.terminate() }
        }
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 4) {
            if child.isRunning { kill(child.processIdentifier, SIGKILL) }
        }
    }
}

private final class CommandBuffer: @unchecked Sendable {
    private let lock = NSLock()
    private var storage = Data()
    private var exceeded = false
    var data: Data { lock.withLock { storage } }
    var overflow: Bool { lock.withLock { exceeded } }
    func append(_ data: Data) {
        lock.withLock {
            guard storage.count + data.count <= 16_000_000 else { exceeded = true; return }
            storage.append(data)
        }
    }
}
