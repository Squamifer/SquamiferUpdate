//
//  WebContentLoader.swift
//  Latest
//
//  Created by Max Langer on 26.09.23.
//  Copyright © 2023 Max Langer. All rights reserved.
//

// Modified for Squamifer Update, 2026. Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
import Foundation

/// Bounded HTTPS fetcher. Release notes do not execute publisher JavaScript or load third-party resources.
final class WebContentLoader {
    private var task: Task<Void, Never>?
    private var requestID = UUID()
    deinit { task?.cancel() }
    func load(from url: URL, contentUpdateHandler: @escaping (Result<String, Error>) -> Void) {
        guard Thread.isMainThread else { DispatchQueue.main.async { self.load(from: url, contentUpdateHandler: contentUpdateHandler) }; return }
        task?.cancel()
        let id = UUID(); requestID = id
        guard NetworkPolicy.isHTTPS(url) else { contentUpdateHandler(.failure(URLError(.secureConnectionFailed))); return }
        task = Task {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.timeoutIntervalForRequest = 30; configuration.timeoutIntervalForResource = 45
            let session = URLSession(configuration: configuration)
            defer { session.invalidateAndCancel() }
            let result: Result<String, Error>
            do {
                let (bytes, response) = try await session.bytes(for: URLRequest(url: url))
                guard response.expectedContentLength <= 2_000_000 else { throw URLError(.dataLengthExceedsMaximum) }
                var data = Data()
                for try await byte in bytes {
                    try Task.checkCancellation()
                    guard data.count < 2_000_000 else { throw URLError(.dataLengthExceedsMaximum) }
                    data.append(byte)
                }
                let content = try NetworkPolicy.validate(data: data, response: response, error: nil, maximumBytes: 2_000_000)
                guard let html = String(data: content, encoding: .utf8) ?? String(data: content, encoding: .isoLatin1) else { throw URLError(.cannotDecodeContentData) }
                result = .success(html)
            } catch { result = .failure(error) }
            await MainActor.run {
                guard self.requestID == id else { return }
                contentUpdateHandler(result)
            }
        }
    }
}
