import AppKit
import IVoxCore

/// Images from ABS cached in memory and in ~/Library/Caches/iVox/<folder>: book covers
/// (`GET /api/items/:id/cover`) and author photos (`GET /api/authors/:id/image`).
@MainActor
final class CoverCache {
    static let width = 480
    typealias Fetch = @Sendable (ABSClient, String) async throws -> Data?

    var session: ABSSession?
    private let fetch: Fetch
    private var images: [String: NSImage] = [:]
    private var missing: Set<String> = []
    private var inflight: [String: Task<NSImage?, Never>] = [:]
    private let dir: URL

    init(folder: String = "covers",
         fetch: @escaping Fetch = { try await $0.cover(itemId: $1, width: CoverCache.width) }) {
        self.fetch = fetch
        dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("iVox/\(folder)", isDirectory: true)
    }

    /// Author photos, at the size the profile header shows them (2× a 132 pt circle).
    static func authorPhotos() -> CoverCache {
        CoverCache(folder: "authors") { try await $0.authorImage(authorId: $1, width: 320) }
    }

    func cached(_ id: String) -> NSImage? { images[id] }

    /// Puts an image in the memory cache (demo mode's generated covers).
    func store(_ image: NSImage, for id: String) { images[id] = image }

    func image(for id: String) async -> NSImage? {
        if let img = images[id] { return img }
        if missing.contains(id) { return nil }
        if let t = inflight[id] { return await t.value }
        let file = dir.appendingPathComponent(Self.safe(id) + ".img")
        let session = session
        let fetch = fetch
        let t = Task<NSImage?, Never> { [dir] in
            if let data = try? Data(contentsOf: file), let img = NSImage(data: data) { return img }
            guard let session,
                  let data = try? await session.withClient({ try await fetch($0, id) }), let img = NSImage(data: data) else { return nil }
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try? data.write(to: file, options: .atomic)
            return img
        }
        inflight[id] = t
        let img = await t.value
        inflight[id] = nil
        if let img { images[id] = img } else { missing.insert(id) }
        return img
    }

    func clear() {
        images = [:]; missing = []
        inflight.values.forEach { $0.cancel() }
        inflight = [:]
    }

    private static func safe(_ id: String) -> String {
        String(id.map { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" ? $0 : "_" })
    }
}
