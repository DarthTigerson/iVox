import AppKit
import IVoxCore

/// Book covers from ABS (`GET /api/items/:id/cover`), cached in memory and in ~/Library/Caches/iVox/covers.
@MainActor
final class CoverCache {
    static let width = 480
    var session: ABSSession?
    private var images: [String: NSImage] = [:]
    private var missing: Set<String> = []
    private var inflight: [String: Task<NSImage?, Never>] = [:]
    private let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("iVox/covers", isDirectory: true)

    func cached(_ id: String) -> NSImage? { images[id] }

    /// Puts an image in the memory cache (demo mode's generated covers).
    func store(_ image: NSImage, for id: String) { images[id] = image }

    func image(for id: String) async -> NSImage? {
        if let img = images[id] { return img }
        if missing.contains(id) { return nil }
        if let t = inflight[id] { return await t.value }
        let file = dir.appendingPathComponent(Self.safe(id) + ".img")
        let session = session
        let t = Task<NSImage?, Never> { [dir] in
            if let data = try? Data(contentsOf: file), let img = NSImage(data: data) { return img }
            guard let session,
                  let data = try? await session.withClient({ try await $0.cover(itemId: id, width: Self.width) }),
                  let img = NSImage(data: data) else { return nil }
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
