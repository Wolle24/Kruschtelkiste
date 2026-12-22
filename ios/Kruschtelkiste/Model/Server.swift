import Foundation

struct Failure: LocalizedError {
    let text: String
    var signedOut = false
    var errorDescription: String? { text }
}

/// Address and credentials of one Kruschtelkiste server.
struct Server: Codable, Equatable {
    var url: URL
    var token = ""
    /// Service token for servers behind Cloudflare Access; empty if not used.
    var accessID = ""
    var accessSecret = ""

    /// Accepts what people type: a missing scheme becomes https.
    static func address(_ text: String) -> URL? {
        var text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        while text.hasSuffix("/") { text.removeLast() }
        if !text.contains("://") { text = "https://" + text }
        guard let parts = URLComponents(string: text), let host = parts.host, !host.isEmpty,
              parts.scheme == "https" || parts.scheme == "http", parts.path.isEmpty, parts.query == nil
        else { return nil }
        return parts.url
    }

    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        // The token travels in a header; the cookie for browsers is not needed.
        config.httpCookieStorage = nil
        config.httpShouldSetCookies = false
        config.timeoutIntervalForRequest = 20
        return URLSession(configuration: config)
    }()

    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.keyEncodingStrategy = .convertToSnakeCase
        return e
    }()

    static func encode(_ body: some Encodable) throws -> Data { try encoder.encode(body) }

    func request(_ method: String, _ path: String, query: [String: String] = [:], body: Data? = nil) async throws -> Data {
        var parts = URLComponents(url: url, resolvingAgainstBaseURL: false)!
        parts.path = "/api" + path
        if !query.isEmpty {
            parts.queryItems = query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        }
        var request = URLRequest(url: parts.url!)
        request.httpMethod = method
        request.httpBody = body
        if !token.isEmpty { request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization") }
        if !accessID.isEmpty {
            request.setValue(accessID, forHTTPHeaderField: "CF-Access-Client-Id")
            request.setValue(accessSecret, forHTTPHeaderField: "CF-Access-Client-Secret")
        }

        let data: Data, response: URLResponse
        do {
            (data, response) = try await Self.session.data(for: request)
        } catch let error as URLError where error.code == .cancelled {
            throw CancellationError()
        } catch {
            throw Failure(text: "Der Server ist nicht erreichbar. \(error.localizedDescription)")
        }
        let http = response as! HTTPURLResponse
        if (200..<300).contains(http.statusCode) {
            // A login page in front of the server also answers with 200.
            if http.mimeType == "text/html" {
                throw Failure(text: "Unter dieser Adresse antwortet eine Webseite statt der Kruschtelkiste. Ist Cloudflare Access davor, trage das Service-Token ein.")
            }
            return data
        }
        struct Problem: Decodable { let error: String }
        let text = (try? Self.decoder.decode(Problem.self, from: data))?.error
        throw Failure(text: text ?? "Der Server antwortet mit Fehler \(http.statusCode).",
                      signedOut: http.statusCode == 401 && text != nil && path != "/login")
    }
}
