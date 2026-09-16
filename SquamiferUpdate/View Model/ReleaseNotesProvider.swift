import AppKit
//
//  ReleaseNotesProvider.swift
//  Latest
//
//  Created by Max Langer on 04.03.22.
//  Copyright © 2022 Max Langer. All rights reserved.
//

/// Handles release notes conversion and loading.
///
/// The object provides release notes in a uniform representation and caches remote contents for faster access.
class ReleaseNotesProvider {
	
	/// The return value, containing either the desired release notes, or an error if unavailable.
	typealias ReleaseNotes = Result<NSAttributedString, Error>
	
	/// Initializes the provider.
	init() {
		self.cache = NSCache()
        cache.countLimit = 64
        cache.totalCostLimit = 4_000_000
	}
	
	/// Tracks the currently requested app.
	///
	/// Used to suppress completion calls from older requests.
    private var currentRequest = UUID()
	
	/// Provides release notes for the given app.
	func releaseNotes(for app: App, with completion: @escaping (ReleaseNotes) -> Void) {
		let request = UUID(); currentRequest = request
        let key = NotesCacheKey(app)
		
		if let releaseNotes = self.cache.object(forKey: key) {
			completion(.success(releaseNotes))
			return
		}

		self.loadReleaseNotes(for: app) { releaseNotes in
			if case .success(let text) = releaseNotes {
				self.cache.setObject(text, forKey: key, cost: text.length * 2)
			}
			
			/// Release notes may be returned late or updated while another app was already requested. Don't forward this update, just cache in case of success.
			guard self.currentRequest == request else { return }
			
			completion(releaseNotes)
		}
	}
	
	
	// MARK: - Release Notes Handling
	
	/// The cache for release notes content.
	///
	/// All content is cached, since any given release notes object requires some sort of modification.
    // App equality only includes the installed bundle version. A newer scan can carry different
    // remote notes for that same version, so cache by immutable snapshot identity instead.
    private final class NotesCacheKey: NSObject {
        let app: App
        init(_ app: App) { self.app = app }
        override var hash: Int { ObjectIdentifier(app).hashValue }
        override func isEqual(_ object: Any?) -> Bool { (object as? NotesCacheKey)?.app === app }
    }
	private var cache: NSCache<NotesCacheKey, NSAttributedString>
	
	/// Object loading HTML content for any given URL.
	private lazy var webContentLoader = WebContentLoader()
	
	private func loadReleaseNotes(for app: App, with completion: @escaping (ReleaseNotes) -> Void) {
		if let releaseNotes = app.releaseNotes {
			switch releaseNotes {
				case .html(let html):
					completion(self.releaseNotes(from: html, baseURL: nil))
				case .url(let url):
					self.releaseNotes(from: url, with: completion)
				case .encoded(let data):
					completion(self.releaseNotes(from: data))
			}
		} else if let error = app.error {
			completion(.failure(error))
		} else {
			completion(.failure(UpdateError.releaseNotesUnavailable))
		}
	}
	
	
	/// Fetches release notes from the given URL.
	private func releaseNotes(from url: URL, with completion: @escaping (ReleaseNotes) -> Void) {
		webContentLoader.load(from: url) { result in
			switch result {
			case .success(let html):
				completion(self.releaseNotes(from: html, baseURL: url))
			case .failure(let error):
				completion(.failure(error))
			}
		}
	}
	
	
	/// Returns rich text from the given HTML string.
    private func releaseNotes(from html: String, baseURL: URL?) -> ReleaseNotes {
        .success(NSAttributedString(string: ReleaseNotesText.plain(html)))
    }
    private func releaseNotes(from data: Data) -> ReleaseNotes {
        guard data.count <= 2_000_000, let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .utf16) else { return .failure(UpdateError.releaseNotesUnavailable) }
        return .success(NSAttributedString(string: ReleaseNotesText.plain(text)))
    }
}

/// Text-only rendering has no active URLs, scripts, images, stylesheets or external entity resolution.
enum ReleaseNotesText {
    static func plain(_ html: String) -> String {
        var text = String(html.prefix(200_000))
        for tag in ["script", "style", "iframe", "object"] {
            text = text.replacingOccurrences(of: "(?is)<" + tag + "\\b[^>]*>.*?</" + tag + "\\s*>", with: "", options: .regularExpression)
        }
        text = text.replacingOccurrences(of: "(?i)<(?:br\\s*/?|/p|/div|/li|/h[1-6])>", with: "\n", options: .regularExpression)
        text = text.replacingOccurrences(of: "(?s)<[^>]*>", with: "", options: .regularExpression)
        for (entity, character) in [("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&#39;", "'"), ("&apos;", "'"), ("&nbsp;", " "), ("&amp;", "&")] { text = text.replacingOccurrences(of: entity, with: character) }
        return text.replacingOccurrences(of: "\n{3,}", with: "\n\n", options: .regularExpression).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
