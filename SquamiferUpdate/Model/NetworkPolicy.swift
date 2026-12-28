// Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.
import Foundation

enum NetworkPolicy {
    static func isHTTPS(_ url: URL) -> Bool {
        url.scheme?.lowercased() == "https" && url.host != nil && url.user == nil && url.password == nil
    }
    /// The server confirmed that the copy named by the request is still current.
    static func isNotModified(_ response: URLResponse?) -> Bool {
        guard let response = response as? HTTPURLResponse, let url = response.url else { return false }
        return response.statusCode == 304 && isHTTPS(url)
    }
    static func validate(data: Data?, response: URLResponse?, error: Error?, maximumBytes: Int = 20_000_000) throws -> Data {
        if let error { throw error }
        guard let response = response as? HTTPURLResponse, let url = response.url, isHTTPS(url) else { throw URLError(.secureConnectionFailed) }
        guard (200...299).contains(response.statusCode) else {
            throw NSError(domain: "fr.squamifer.Update.network", code: response.statusCode,
                          userInfo: [NSLocalizedDescriptionKey: String(format: NSLocalizedString("HTTPError", comment: "HTTP failure"), response.statusCode)])
        }
        guard let data, !data.isEmpty, data.count <= maximumBytes else { throw URLError(.cannotDecodeContentData) }
        return data
    }
}
