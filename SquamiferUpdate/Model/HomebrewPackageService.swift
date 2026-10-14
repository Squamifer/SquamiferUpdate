// Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
import AppKit
import CryptoKit
import Darwin

struct HomebrewTransferLimits: Sendable {
    var metadata: Int = HomebrewSetupPolicy.metadataLimit
    var package: Int64 = HomebrewSetupPolicy.packageLimit
}

/// Owns only UUID attempts in a private application cache. It never installs software.
actor HomebrewPackageService: HomebrewPackagePreparing {
    static var defaultCache: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("fr.squamifer.Update/HomebrewSetup", isDirectory: true)
    }
    private let cacheRoot: URL
    private let configuration: URLSessionConfiguration
    private let limits: HomebrewTransferLimits
    private let validateSystem: @Sendable (URL) async throws -> Void
    private let now: @Sendable () -> Date
    private let installerIsRunning: @Sendable () -> Bool
    private var active = Set<String>()

    init(cacheRoot: URL = HomebrewPackageService.defaultCache, configuration: URLSessionConfiguration = .ephemeral,
         limits: HomebrewTransferLimits = HomebrewTransferLimits(),
         now: @escaping @Sendable () -> Date = { Date() },
         installerIsRunning: @escaping @Sendable () -> Bool = { !NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.installer").isEmpty },
         validateSystem: @escaping @Sendable (URL) async throws -> Void = { try await HomebrewPackageService.checkSystemTrust($0) }) {
        self.cacheRoot = cacheRoot.deletingLastPathComponent().resolvingSymlinksInPath().standardizedFileURL
            .appendingPathComponent(cacheRoot.lastPathComponent, isDirectory: true)
        self.configuration = configuration.copy() as! URLSessionConfiguration
        self.limits = limits; self.now = now; self.installerIsRunning = installerIsRunning; self.validateSystem = validateSystem
    }

    func prepare(progress: @escaping @Sendable (HomebrewPackageProgress) -> Void) async throws -> PreparedHomebrewPackage {
        try Task.checkCancellation()
        try ensureCache()
        let directory = cacheRoot.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        active.insert(directory.lastPathComponent)
        var prepared = false
        defer {
            active.remove(directory.lastPathComponent)
            if !prepared { try? FileManager.default.removeItem(at: directory) }
        }
        let metadata = try await HomebrewHTTPTransfer(configuration: configuration, limit: Int64(min(limits.metadata, HomebrewSetupPolicy.metadataLimit)))
            .run(url: HomebrewSetupPolicy.endpoint)
        let release = try HomebrewSetupPolicy.parseRelease(metadata.data)
        guard release.byteCount <= min(limits.package, HomebrewSetupPolicy.packageLimit) else { throw HomebrewSetupError.invalidDownload }
        try Task.checkCancellation()
        let file = directory.appendingPathComponent("Homebrew.pkg")
        let transfer = try HomebrewHTTPTransfer(configuration: configuration, limit: min(limits.package, HomebrewSetupPolicy.packageLimit),
                                                expected: release.byteCount, fileURL: file, progress: progress)
        let result = try await transfer.run(url: release.url)
        guard result.byteCount == release.byteCount, result.sha256 == release.sha256 else { throw HomebrewSetupError.invalidDownload }
        try addQuarantine(to: file)
        try Task.checkCancellation()
        progress(.verifying)
        let package = PreparedHomebrewPackage(fileURL: file, release: release)
        try await validateForOpening(package)
        try Task.checkCancellation()
        prepared = true
        return package
    }

    func validateForOpening(_ package: PreparedHomebrewPackage) async throws {
        try Task.checkCancellation()
        guard ownedAttempt(for: package.fileURL) != nil else { throw HomebrewSetupError.invalidPackage }
        let identity = try hashAndIdentity(package)
        try await validateSystem(package.fileURL)
        try Task.checkCancellation()
        // Detect replacement/modification while the independent tools examined the path.
        guard try hashAndIdentity(package) == identity, ownedAttempt(for: package.fileURL) != nil else { throw HomebrewSetupError.invalidPackage }
    }

    func discard(_ package: PreparedHomebrewPackage) {
        guard let directory = ownedAttempt(for: package.fileURL), !active.contains(directory.lastPathComponent) else { return }
        try? FileManager.default.removeItem(at: directory)
    }

    func cleanup() throws {
        guard FileManager.default.fileExists(atPath: cacheRoot.path) else { return }
        try ensureCache()
        guard !installerIsRunning() else { return }
        for directory in try FileManager.default.contentsOfDirectory(at: cacheRoot, includingPropertiesForKeys: nil) {
            guard !active.contains(directory.lastPathComponent), isPrivateDirectory(directory), UUID(uuidString: directory.lastPathComponent) != nil,
                  let attributes = try? FileManager.default.attributesOfItem(atPath: directory.path),
                  let date = attributes[.modificationDate] as? Date, now().timeIntervalSince(date) > 7 * 86400,
                  let entries = try? FileManager.default.contentsOfDirectory(atPath: directory.path),
                  Set(entries).isSubset(of: ["Homebrew.pkg"]) else { continue }
            try FileManager.default.removeItem(at: directory)
        }
    }

    private func ensureCache() throws {
        if !FileManager.default.fileExists(atPath: cacheRoot.path) {
            try FileManager.default.createDirectory(at: cacheRoot, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        }
        guard isPrivateDirectory(cacheRoot) else { throw HomebrewSetupError.invalidPackage }
    }
    private func isPrivateDirectory(_ url: URL) -> Bool {
        guard let info = try? FileManager.default.attributesOfItem(atPath: url.path),
              info[.type] as? FileAttributeType == .typeDirectory,
              (info[.ownerAccountID] as? NSNumber)?.intValue == Int(getuid()),
              let mode = (info[.posixPermissions] as? NSNumber)?.intValue, mode & 0o077 == 0 else { return false }
        return true
    }
    private func ownedAttempt(for file: URL) -> URL? {
        let directory = file.deletingLastPathComponent().standardizedFileURL
        guard file.isFileURL, file == file.standardizedFileURL, file.lastPathComponent == "Homebrew.pkg",
              directory.deletingLastPathComponent() == cacheRoot, UUID(uuidString: directory.lastPathComponent) != nil,
              isPrivateDirectory(cacheRoot), isPrivateDirectory(directory),
              (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) == ["Homebrew.pkg"] else { return nil }
        return directory
    }

    private struct Identity: Equatable { let device: Int32; let inode: UInt64; let size: Int64; let seconds: Int; let nanos: Int }
    private func hashAndIdentity(_ package: PreparedHomebrewPackage) throws -> Identity {
        let descriptor = open(package.fileURL.path, O_RDONLY | O_NOFOLLOW)
        guard descriptor >= 0 else { throw HomebrewSetupError.invalidPackage }
        let file = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        defer { try? file.close() }
        var before = stat()
        guard fstat(descriptor, &before) == 0, before.st_mode & S_IFMT == S_IFREG, before.st_uid == getuid(),
              before.st_mode & 0o077 == 0, before.st_nlink == 1,
              before.st_size == package.release.byteCount, before.st_size <= HomebrewSetupPolicy.packageLimit else { throw HomebrewSetupError.invalidPackage }
        var hash = SHA256(), count: Int64 = 0
        while let data = try file.read(upToCount: 128 * 1024), !data.isEmpty {
            try Task.checkCancellation()
            count += Int64(data.count)
            guard count <= package.release.byteCount else { throw HomebrewSetupError.invalidPackage }
            hash.update(data: data)
        }
        guard count == package.release.byteCount, hash.finalize().map({ String(format: "%02x", $0) }).joined() == package.release.sha256 else { throw HomebrewSetupError.invalidPackage }
        var after = stat(), current = stat()
        guard fstat(descriptor, &after) == 0, lstat(package.fileURL.path, &current) == 0,
              before.st_dev == after.st_dev, before.st_ino == after.st_ino, before.st_size == after.st_size,
              before.st_mtimespec.tv_sec == after.st_mtimespec.tv_sec, before.st_mtimespec.tv_nsec == after.st_mtimespec.tv_nsec,
              current.st_mode & S_IFMT == S_IFREG, current.st_dev == before.st_dev, current.st_ino == before.st_ino else { throw HomebrewSetupError.invalidPackage }
        return Identity(device: before.st_dev, inode: before.st_ino, size: before.st_size, seconds: before.st_mtimespec.tv_sec, nanos: before.st_mtimespec.tv_nsec)
    }
    private func addQuarantine(to url: URL) throws {
        let descriptor = open(url.path, O_RDWR | O_NOFOLLOW)
        guard descriptor >= 0 else { throw HomebrewSetupError.invalidPackage }
        defer { close(descriptor) }
        // Never remove or replace an existing quarantine attribute.
        if fgetxattr(descriptor, "com.apple.quarantine", nil, 0, 0, 0) >= 0 { return }
        guard errno == ENOATTR else { throw HomebrewSetupError.invalidPackage }
        let value = Data("0001;\(String(Int(now().timeIntervalSince1970), radix: 16));Squamifer Update;\(UUID().uuidString)".utf8)
        let result = value.withUnsafeBytes { fsetxattr(descriptor, "com.apple.quarantine", $0.baseAddress, $0.count, 0, XATTR_CREATE) }
        guard result == 0 else { throw HomebrewSetupError.invalidPackage }
    }

    nonisolated static func checkSystemTrust(_ url: URL) async throws {
        let env = ["PATH": "/usr/bin:/bin:/usr/sbin:/sbin", "LANG": "en_US.UTF-8", "LC_ALL": "C", "HOME": FileManager.default.homeDirectoryForCurrentUser.path]
        let status = try await CommandRunner().run(executable: URL(fileURLWithPath: "/usr/sbin/spctl"), arguments: ["--status"], environment: env, timeout: 10)
        let signature = try await CommandRunner().run(executable: URL(fileURLWithPath: "/usr/sbin/pkgutil"), arguments: ["--check-signature", url.path], environment: env, timeout: 60)
        let assessment: CommandResult?
        if assessmentIsDisabled(status) {
            // The user permits this configuration. An override is not trust evidence: pkgutil must independently prove signature AND notarization.
            assessment = nil
        } else {
            assessment = try await CommandRunner().run(executable: URL(fileURLWithPath: "/usr/sbin/spctl"), arguments: ["--assess", "--type", "install", "--verbose=4", url.path], environment: env, timeout: 120)
        }
        try validateTrust(signature: signature, assessment: assessment, status: status)
    }
    private nonisolated static func assessmentIsDisabled(_ result: CommandResult) -> Bool {
        // spctl --status uses exit 1 for the documented disabled state; other failures remain unknown.
        [0, 1].contains(result.exitStatus) && String(decoding: result.stdout + result.stderr, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines) == "assessments disabled"
    }
    nonisolated static func validateTrust(signature: CommandResult, assessment: CommandResult?, status: CommandResult) throws {
        func lines(_ result: CommandResult) -> [String] {
            String(decoding: result.stdout + result.stderr, as: UTF8.self).split(separator: "\n").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        }
        let signed = lines(signature), policy = lines(status)
        let trustedSignature = signed.contains("Status: signed by a certificate trusted by macOS") ||
            signed.contains("Status: signed by a developer certificate issued by Apple for distribution")
        let disabled = assessmentIsDisabled(status)
        guard signature.exitStatus == 0,
              (status.exitStatus == 0 && policy == ["assessments enabled"]) || disabled,
              trustedSignature, signed.contains("Notarization: trusted by the Apple notary service"),
              signed.contains(where: { $0.hasPrefix("1. Developer ID Installer: ") }),
              signed.contains(where: { $0.hasSuffix("Developer ID Certification Authority") }),
              signed.contains(where: { $0.hasSuffix("Apple Root CA") }) else { throw HomebrewSetupError.untrustedPackage }
        // Explicit product policy: the independently verified official package also works with Gatekeeper off / All Sources.
        if disabled { return }
        guard let assessment else { throw HomebrewSetupError.untrustedPackage }
        let assessed = lines(assessment)
        guard assessment.exitStatus == 0, assessed.first?.hasSuffix(": accepted") == true,
              assessed.contains("source=Notarized Developer ID"),
              assessed.contains(where: { $0.hasPrefix("origin=Developer ID Installer: ") }),
              !assessed.contains(where: { $0.localizedCaseInsensitiveContains("override") || $0.localizedCaseInsensitiveContains("disabled") }) else { throw HomebrewSetupError.untrustedPackage }
    }
}

private struct HomebrewTransferResult { let data: Data; let sha256: String; let byteCount: Int64 }

/// Each transfer has one delegate/continuation. The lock also serializes cancellation with disk writes.
private final class HomebrewHTTPTransfer: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    private let lock = NSLock()
    private let configuration: URLSessionConfiguration
    private let limit: Int64
    private let expected: Int64?
    private let progress: @Sendable (HomebrewPackageProgress) -> Void
    private var file: FileHandle?
    private var session: URLSession?
    private var task: URLSessionDataTask?
    private var continuation: CheckedContinuation<HomebrewTransferResult, Error>?
    private var finished = false
    private var cancelled = false
    private var hasResponse = false
    private var redirects = 0
    private var count: Int64 = 0
    private var data = Data()
    private var hasher = SHA256()

    init(configuration: URLSessionConfiguration, limit: Int64) {
        self.configuration = configuration; self.limit = limit; expected = nil; progress = { _ in }
    }
    init(configuration: URLSessionConfiguration, limit: Int64, expected: Int64, fileURL: URL,
         progress: @escaping @Sendable (HomebrewPackageProgress) -> Void) throws {
        self.configuration = configuration; self.limit = limit; self.expected = expected; self.progress = progress
        let descriptor = open(fileURL.path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, 0o600)
        guard descriptor >= 0 else { throw HomebrewSetupError.invalidPackage }
        file = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
    }
    func run(url: URL) async throws -> HomebrewTransferResult {
        try await withTaskCancellationHandler(operation: {
            try await withCheckedThrowingContinuation { continuation in
                lock.lock()
                guard !cancelled else { lock.unlock(); continuation.resume(throwing: CancellationError()); return }
                self.continuation = continuation
                let config = configuration.copy() as! URLSessionConfiguration
                config.httpCookieStorage = nil; config.httpShouldSetCookies = false; config.urlCredentialStorage = nil; config.urlCache = nil
                config.requestCachePolicy = .reloadIgnoringLocalCacheData
                config.timeoutIntervalForRequest = 30; config.timeoutIntervalForResource = expected == nil ? 45 : 600
                let queue = OperationQueue(); queue.maxConcurrentOperationCount = 1; queue.qualityOfService = .utility
                let session = URLSession(configuration: config, delegate: self, delegateQueue: queue)
                var request = URLRequest(url: url)
                request.setValue("SquamiferUpdate", forHTTPHeaderField: "User-Agent")
                request.setValue(expected == nil ? "application/vnd.github+json" : "application/octet-stream", forHTTPHeaderField: "Accept")
                request.setValue("identity", forHTTPHeaderField: "Accept-Encoding")
                self.session = session; task = session.dataTask(with: request)
                let work = task
                lock.unlock()
                work?.resume()
            }
        }, onCancel: { [self] in
            lock.withLock { cancelled = true }
            finish(CancellationError())
        })
    }
    private func finish(_ error: Error? = nil) {
        lock.lock()
        guard !finished, continuation != nil else { lock.unlock(); return }
        finished = true
        var error = error
        if error == nil && (!hasResponse || (expected != nil && count != expected)) { error = HomebrewSetupError.invalidDownload }
        do { try file?.synchronize(); try file?.close() } catch let closeError { if error == nil { error = closeError } }
        file = nil
        let result = HomebrewTransferResult(data: data, sha256: hasher.finalize().map { String(format: "%02x", $0) }.joined(), byteCount: count)
        let continuation = self.continuation; self.continuation = nil
        let session = self.session; self.session = nil; task = nil
        lock.unlock()
        session?.invalidateAndCancel()
        if let error { continuation?.resume(throwing: error) } else { continuation?.resume(returning: result) }
    }
    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse, completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        let accepted = lock.withLock { () -> Bool in
            guard !finished, let http = response as? HTTPURLResponse, http.statusCode == 200,
                  response.expectedContentLength <= limit,
                  expected == nil || response.expectedContentLength < 0 || response.expectedContentLength == expected,
                  http.value(forHTTPHeaderField: "Content-Encoding") == nil || http.value(forHTTPHeaderField: "Content-Encoding") == "identity" else { return false }
            hasResponse = true
            return true
        }
        completionHandler(accepted ? .allow : .cancel)
        if !accepted { finish(HomebrewSetupError.invalidDownload) }
    }
    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive chunk: Data) {
        do {
            let received: Int64? = try lock.withLock {
                guard !finished else { return nil }
                guard hasResponse, Int64(chunk.count) <= limit - count,
                      expected == nil || Int64(chunk.count) <= expected! - count else { throw HomebrewSetupError.invalidDownload }
                if let file { try file.write(contentsOf: chunk) } else { data.append(chunk) }
                hasher.update(data: chunk); count += Int64(chunk.count)
                return count
            }
            if let received, expected != nil { progress(.downloading(received: received, total: expected)) }
        } catch { finish(error) }
    }
    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) { finish(error) }
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        let accepted = lock.withLock { () -> Bool in
            redirects += 1
            return !finished && request.url.map { HomebrewSetupPolicy.acceptsRedirect($0, count: redirects) } == true
        }
        completionHandler(accepted ? request : nil)
        if !accepted { finish(HomebrewSetupError.invalidDownload) }
    }
}
