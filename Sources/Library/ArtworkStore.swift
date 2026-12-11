import UIKit

/// Cover art lives on disk as 640px JPEG thumbnails in Caches, keyed by the
/// track's path, with an in-memory NSCache in front. Tracks never hold image
/// data themselves, so a library of thousands of songs stays light.
final class ArtworkStore: @unchecked Sendable {
    static let shared = ArtworkStore()

    private let cache = NSCache<NSString, UIImage>()
    let directory: URL

    private init() {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        directory = caches.appendingPathComponent("artwork", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        cache.countLimit = 400
    }

    /// FNV-1a: stable across launches, unlike `hashValue`.
    static func key(for id: String) -> String {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in id.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x100000001b3
        }
        return String(hash, radix: 16)
    }

    func fileURL(for id: String) -> URL {
        directory.appendingPathComponent(Self.key(for: id) + ".jpg")
    }

    func cached(_ id: String) -> UIImage? {
        cache.object(forKey: id as NSString)
    }

    func load(_ id: String) async -> UIImage? {
        if let hit = cached(id) { return hit }
        let url = fileURL(for: id)
        let image = await Task.detached(priority: .userInitiated) { () -> UIImage? in
            guard let data = try? Data(contentsOf: url), let img = UIImage(data: data) else { return nil }
            return img.preparingForDisplay() ?? img
        }.value
        if let image { cache.setObject(image, forKey: id as NSString) }
        return image
    }

    /// Downscale, persist, and return the thumbnail. Safe off the main thread.
    @discardableResult
    func store(_ data: Data, for id: String) -> UIImage? {
        guard let source = UIImage(data: data), source.size.width > 0, source.size.height > 0 else { return nil }
        let target: CGFloat = 640
        let scale = min(1, target / max(source.size.width, source.size.height))
        let size = CGSize(width: (source.size.width * scale).rounded(),
                          height: (source.size.height * scale).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let thumb = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            source.draw(in: CGRect(origin: .zero, size: size))
        }
        if let jpg = thumb.jpegData(compressionQuality: 0.85) {
            try? jpg.write(to: fileURL(for: id), options: .atomic)
        }
        cache.setObject(thumb, forKey: id as NSString)
        return thumb
    }

    func remove(_ id: String) {
        cache.removeObject(forKey: id as NSString)
        try? FileManager.default.removeItem(at: fileURL(for: id))
    }
}
