import Foundation
import Observation
import UIKit

/// The signed-in server and everything the pages share.
@MainActor @Observable
final class Session {
    private(set) var server: Server?
    private(set) var places: [Place] = []
    /// How many items are running low.
    private(set) var lowItems = 0
    /// How many items still need a name.
    private(set) var unnamed = 0
    /// Goes up with every change, so open pages know when to load again.
    private(set) var revision = 0
    /// Shown as an alert.
    var problem: String?

    /// Kept after signing out, so only the password has to be typed again.
    private(set) var lastServer: Server?
    @ObservationIgnored private let photos = NSCache<NSString, UIImage>()
    @ObservationIgnored private let files = PhotoCache()

    init() {
        if let data = Keychain.load(), let saved = try? JSONDecoder().decode(Server.self, from: data) {
            lastServer = saved
            server = saved.token.isEmpty ? nil : saved
        }
    }

    func signIn(_ candidate: Server, name: String, password: String) async throws {
        struct Answer: Decodable { let token: String }
        var candidate = candidate
        candidate.token = ""
        let body = try Server.encode(["name": name, "password": password])
        let data = try await candidate.request("POST", "/login", query: ["client": "app"], body: body)
        guard let answer = try? Server.decoder.decode(Answer.self, from: data) else {
            throw Failure(text: "Unter dieser Adresse läuft keine Kruschtelkiste.")
        }
        candidate.token = answer.token
        keep(candidate)
    }

    func signOut() async {
        _ = try? await server?.request("POST", "/logout")
        forget()
    }

    private func keep(_ new: Server) {
        lastServer = new
        server = new.token.isEmpty ? nil : new
        if let data = try? JSONEncoder().encode(new) { Keychain.save(data) }
    }

    private func forget() {
        guard var old = server else { return }
        old.token = ""
        places = []
        lowItems = 0
        unnamed = 0
        photos.removeAllObjects()
        Task { await files.clear() }
        keep(old)
    }

    @discardableResult
    private func request(_ method: String, _ path: String, query: [String: String] = [:], body: Data? = nil) async throws -> Data {
        guard let server else { throw CancellationError() }
        do {
            return try await server.request(method, path, query: query, body: body)
        } catch let failure as Failure where failure.signedOut {
            forget()
            throw failure
        }
    }

    func get<T: Decodable>(_ path: String, query: [String: String] = [:]) async throws -> T {
        let data = try await request("GET", path, query: query)
        do {
            return try Server.decoder.decode(T.self, from: data)
        } catch {
            throw Failure(text: "App und Server passen nicht zusammen. Bitte beide auf den neuesten Stand bringen.")
        }
    }

    func send(_ method: String, _ path: String, _ body: some Encodable) async throws {
        try await request(method, path, body: Server.encode(body))
        revision += 1
    }

    func send(_ method: String, _ path: String) async throws {
        try await request(method, path)
        revision += 1
    }

    /// Sends something and returns the answer.
    func post<T: Decodable>(_ path: String, _ body: some Encodable) async throws -> T {
        let data = try await request("POST", path, body: Server.encode(body))
        revision += 1
        return try Server.decoder.decode(T.self, from: data)
    }

    private struct Created: Decodable { let id: Int }

    /// Creates something and returns its id.
    func create(_ path: String, _ body: some Encodable) async throws -> Int {
        let data = try await request("POST", path, body: Server.encode(body))
        revision += 1
        return try Server.decoder.decode(Created.self, from: data).id
    }

    func loadShared() async throws {
        places = try await get("/locations")
        let low: [FoundItem] = try await get("/reorder")
        lowItems = low.count
        // An older server ignores the filter and sends everything.
        let open: [FoundItem] = try await get("/items", query: ["unnamed": "1"])
        unnamed = open.filter { $0.item.unnamed == true }.count
    }

    /// Runs an action for a button and shows what went wrong.
    func attempt(_ action: () async throws -> Void) async {
        do {
            try await action()
        } catch is CancellationError {
        } catch {
            problem = error.localizedDescription
        }
    }

    func resolve(_ code: String) async throws -> Route {
        struct Target: Decodable { let type: String; let id: Int }
        let target: Target = try await get("/codes/" + code)
        return target.type == "item" ? .item(target.id) : .place(target.id)
    }

    // MARK: Photos and labels

    func photo(_ name: String) async -> UIImage? {
        if let cached = photos.object(forKey: name as NSString) { return cached }
        if let data = await files.load(name), let image = UIImage(data: data) {
            photos.setObject(image, forKey: name as NSString)
            return image
        }
        guard let data = try? await request("GET", "/photos/" + name), let image = UIImage(data: data) else { return nil }
        // Signed out in the meantime: nothing of that account stays on the device.
        guard server != nil else { return nil }
        photos.setObject(image, forKey: name as NSString)
        await files.save(data, as: name)
        return image
    }

    /// Uploads a photo, or removes it if there is none.
    func setPhoto(_ image: UIImage?, at path: String) async throws {
        try await request("PUT", path + "/photo", body: image?.forUpload())
        revision += 1
    }

    func labelPDF(codes: [String], copies: Int, format: String, skip: Int) async throws -> Data {
        let codes = codes.flatMap { Array(repeating: $0, count: copies) }.joined(separator: ",")
        return try await request("GET", "/labels.pdf", query: ["codes": codes, "format": format, "skip": String(skip)])
    }
}

extension UIImage {
    /// At most 1600 pixels wide or high, like in the web interface.
    func forUpload() -> Data? {
        let longest = max(size.width, size.height) * scale
        let factor = min(1, 1600 / longest) * scale
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let target = CGSize(width: (size.width * factor).rounded(), height: (size.height * factor).rounded())
        return UIGraphicsImageRenderer(size: target, format: format).jpegData(withCompressionQuality: 0.85) { _ in
            draw(in: CGRect(origin: .zero, size: target))
        }
    }
}
