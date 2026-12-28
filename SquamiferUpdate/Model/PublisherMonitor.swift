// Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
import Foundation
import Security

/// Who signed an application, according to its signature.
struct Publisher: Codable, Equatable {
    let team: String
    /// Only Developer ID certificates name their owner; the App Store signs on behalf of publishers.
    var name: String?
    var label: String { name.map { String(format: NSLocalizedString("PublisherNameFormat", comment: "Publisher name in quotation marks"), $0) } ?? String(format: NSLocalizedString("PublisherTeamFormat", comment: "Publisher known by its identifier only"), team) }
}

struct PublisherChange: Equatable {
    let previous: Publisher
    /// `nil` when the application no longer names a verifiable publisher.
    let current: Publisher?
    var explanation: String {
        let before = previous.label
        guard let current else { return String(format: NSLocalizedString("PublisherMissingFormat", comment: "Signature without publisher"), before) }
        let after = current.label
        // The same name with another identifier would otherwise read as no change at all.
        return String(format: NSLocalizedString("PublisherChangedFormat", comment: "Previous and current publisher"),
                      before == after ? "\(before) (\(previous.team))" : before, before == after ? "\(after) (\(current.team))" : after)
    }
}

/// Remembers the publisher of every application and reports when another one takes over.
///
/// The first publisher seen is accepted silently. It is only replaced once the user has acknowledged the new one.
/// Signatures are described here, not verified: installations have their own, complete verification.
final class PublisherMonitor {
    enum Reading: Equatable { case unreadable, anonymous, identified(Publisher) }
    private struct Record: Codable, Equatable {
        var publisher: Publisher
        /// Avoids opening the signature again while the application stays the same.
        var fingerprint: String
    }
    private static let key = "KnownPublishers"
    private let defaults: UserDefaults
    private let confirmationDelay: TimeInterval
    private let read: (URL) -> Reading
    private let queue = DispatchQueue(label: "fr.squamifer.Update.publishers", qos: .utility)
    private lazy var records: [String: Record] = defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode([String: Record].self, from: $0) } ?? [:]

    init(defaults: UserDefaults = .standard, confirmationDelay: TimeInterval = 5, read: @escaping (URL) -> Reading = PublisherMonitor.reading(at:)) {
        self.defaults = defaults; self.confirmationDelay = confirmationDelay; self.read = read
    }

    /// Calls back with the state of each application. A suspected change is read again after a delay first, because an
    /// application being replaced can be incomplete for a moment.
    func inspect(_ bundles: [App.Bundle], completion: @escaping ([URL: PublisherChange]) -> Void) {
        queue.async {
            let suspects = bundles.filter { self.change(of: $0) != nil }
            self.save()
            guard !suspects.isEmpty else { return completion([:]) }
            self.queue.asyncAfter(deadline: .now() + self.confirmationDelay) {
                let changes = suspects.compactMap { bundle in self.change(of: bundle).map { (bundle.identifier, $0) } }
                self.save()
                completion(Dictionary(changes) { $1 })
            }
        }
    }

    /// Accepts the current publisher of the application as the one to expect from now on.
    func acknowledge(_ change: PublisherChange, for bundle: App.Bundle) {
        queue.async {
            if let current = change.current {
                self.records[bundle.fileURL.path] = Record(publisher: current, fingerprint: Self.fingerprint(of: bundle))
            } else { self.records.removeValue(forKey: bundle.fileURL.path) }
            self.save()
        }
    }

    private func change(of bundle: App.Bundle) -> PublisherChange? {
        let path = bundle.fileURL.path, fingerprint = Self.fingerprint(of: bundle), known = records[path]
        if let known, known.fingerprint == fingerprint { return nil }
        let reading = read(bundle.fileURL)
        guard let known else {
            if case .identified(let publisher) = reading { records[path] = Record(publisher: publisher, fingerprint: fingerprint) }
            return nil
        }
        switch reading {
        case .unreadable: return nil
        case .anonymous: return PublisherChange(previous: known.publisher, current: nil)
        case .identified(let publisher) where publisher.team == known.publisher.team:
            records[path] = Record(publisher: Publisher(team: publisher.team, name: publisher.name ?? known.publisher.name), fingerprint: fingerprint)
            return nil
        case .identified(let publisher): return PublisherChange(previous: known.publisher, current: publisher)
        }
    }
    private func save() {
        guard let data = try? JSONEncoder().encode(records), (defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode([String: Record].self, from: $0) } ?? [:]) != records else { return }
        defaults.set(data, forKey: Self.key)
    }

    private static func fingerprint(of bundle: App.Bundle) -> String {
        let signature = bundle.fileURL.appendingPathComponent("Contents/_CodeSignature/CodeResources")
        let sealed = try? signature.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
        return [bundle.version.versionNumber, bundle.version.buildNumber, String(bundle.modificationDate.timeIntervalSince1970), sealed.map { String($0.timeIntervalSince1970) }]
            .map { $0 ?? "" }.joined(separator: "|")
    }

    static func reading(at url: URL) -> Reading {
        var code: SecStaticCode?, information: CFDictionary?
        guard url.isFileURL, SecStaticCodeCreateWithPath(url as CFURL, [], &code) == errSecSuccess, let code,
              SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation), &information) == errSecSuccess,
              let values = information as? [String: Any] else { return .unreadable }
        guard let team = values[kSecCodeInfoTeamIdentifier as String] as? String, !team.isEmpty else { return .anonymous }
        let leaf = (values[kSecCodeInfoCertificates as String] as? [SecCertificate])?.first
        return .identified(Publisher(team: team, name: leaf.flatMap { SecCertificateCopySubjectSummary($0) as String? }.flatMap { name(in: $0, team: team) }))
    }
    /// Extracts “Example Inc.” from “Developer ID Application: Example Inc. (TEAMID)”.
    static func name(in certificate: String, team: String) -> String? {
        let prefix = "Developer ID Application: ", suffix = " (\(team))"
        guard certificate.hasPrefix(prefix), certificate.hasSuffix(suffix), certificate.count > prefix.count + suffix.count else { return nil }
        return String(certificate.dropFirst(prefix.count).dropLast(suffix.count))
    }
}
