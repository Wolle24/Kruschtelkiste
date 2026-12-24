import Foundation

/// Keeps loaded photos on the device, in the app's own cache folder and not in the photo library.
/// The server gives every photo a new name, so a file never goes out of date.
actor PhotoCache {
    private let folder: URL
    private let limit: Int
    private var trimmed = false

    init(folder: URL = .cachesDirectory.appending(path: "Fotos"), limit: Int = 300_000_000) {
        self.folder = folder
        self.limit = limit
    }

    func load(_ name: String) -> Data? {
        let file = folder.appending(path: name)
        guard let data = try? Data(contentsOf: file) else { return nil }
        // The date tells which photos were not looked at for the longest time.
        try? FileManager.default.setAttributes([.modificationDate: Date.now], ofItemAtPath: file.path)
        return data
    }

    func save(_ data: Data, as name: String) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? data.write(to: folder.appending(path: name), options: .atomic)
        // Once per start is enough to keep the folder from growing forever.
        if !trimmed {
            trimmed = true
            trim()
        }
    }

    func clear() {
        try? FileManager.default.removeItem(at: folder)
    }

    /// Removes the photos not seen for the longest time until the rest fits the limit.
    func trim() {
        let keys: Set<URLResourceKey> = [.fileSizeKey, .contentModificationDateKey]
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: Array(keys))) ?? []
        let known = files.compactMap { file -> (file: URL, size: Int, date: Date)? in
            guard let values = try? file.resourceValues(forKeys: keys) else { return nil }
            return (file, values.fileSize ?? 0, values.contentModificationDate ?? .distantPast)
        }
        var total = 0
        for photo in known.sorted(by: { $0.date > $1.date }) {
            total += photo.size
            if total > limit { try? FileManager.default.removeItem(at: photo.file) }
        }
    }
}
