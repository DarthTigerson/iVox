import CryptoKit
import Foundation

/// The parts of Audiobookshelf the sync needs (ABSClient conforms; tests use a fake).
public protocol ProgressService: Sendable {
    func progress(itemId: String) async throws -> ABSProgress?
    func updateProgress(_ p: ABSProgress) async throws
    func syncLocalSession(_ s: ListeningSession, deviceName: String) async throws
}

extension ABSClient: ProgressService {}

/// Everything iVox remembers about one device between syncs.
public struct IVoxState: Codable, Sendable, Equatable {
    public var books: [BookOnDevice] = []
    public var snapshot: SyncSnapshot?
    /// Last successful sync per book (a failed book keeps its old window, so retries reuse the session id).
    public var bookSyncedAt: [String: Date] = [:]
    public init() {}
}

public final class StateStore: Sendable {
    public let url: URL
    public init(url: URL) { self.url = url }

    /// `~/Library/Application Support/iVox/state-<kind>.json`
    public static func `default`(for kind: DeviceKind) -> StateStore {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("iVox")
        return StateStore(url: dir.appendingPathComponent("state-\(kind.rawValue).json"))
    }

    public func load() -> IVoxState {
        guard let data = try? Data(contentsOf: url) else { return IVoxState() }
        return (try? JSONDecoder().decode(IVoxState.self, from: data)) ?? IVoxState()
    }

    public func save(_ state: IVoxState) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let enc = JSONEncoder(); enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        try enc.encode(state).write(to: url, options: .atomic)
    }
}

public struct SyncReport: Sendable, Equatable {
    public var results: [BookSyncResult]
    public var errors: [String]
    public var date: Date
    /// Books iVox had added that are no longer in the iPod's database (e.g. a Finder sync rewrote it); forgotten.
    public var removedOutsideIVox: [String] = []
    /// What the automatic repair at the start of the sync did.
    public var repair = RepairReport()
    public var totalListened: Double { results.reduce(0) { $0 + $1.listened } }

    public init(results: [BookSyncResult], errors: [String], date: Date, removedOutsideIVox: [String] = [],
                repair: RepairReport = RepairReport()) {
        self.results = results; self.errors = errors; self.date = date; self.removedOutsideIVox = removedOutsideIVox
        self.repair = repair
    }
}

/// Result of `SyncEngine.repair`: books put back into the iPod's database, books forgotten because their
/// files are gone, and bytes of leftover files deleted.
public struct RepairReport: Sendable, Equatable {
    public var restored: [String] = []
    public var forgotten: [String] = []
    public var freedBytes: Int64 = 0
    public var didSomething: Bool { !restored.isEmpty || !forgotten.isEmpty || freedBytes > 0 }
    public init(restored: [String] = [], forgotten: [String] = [], freedBytes: Int64 = 0) {
        self.restored = restored; self.forgotten = forgotten; self.freedBytes = freedBytes
    }
}

public final class SyncEngine: Sendable {
    let store: StateStore
    let service: ProgressService
    let deviceName: String
    let now: @Sendable () -> Date

    public init(store: StateStore, service: ProgressService, deviceName: String, now: @escaping @Sendable () -> Date = { Date() }) {
        self.store = store; self.service = service; self.deviceName = deviceName; self.now = now
    }

    /// Deterministic UUID for a book's sync window, so a retried session updates instead of duplicating.
    public static func sessionId(libraryItemId: String, since: Date) -> String {
        let digest = SHA256.hash(data: Data("\(libraryItemId)|\(since.timeIntervalSince1970)".utf8))
        var b = Array(digest.prefix(16))
        b[6] = (b[6] & 0x0F) | 0x50; b[8] = (b[8] & 0x3F) | 0x80   // RFC 4122 v5-style
        let hex = b.map { String(format: "%02x", $0) }.joined()
        let i = hex.startIndex
        func s(_ a: Int, _ z: Int) -> Substring { hex[hex.index(i, offsetBy: a)..<hex.index(i, offsetBy: z)] }
        return "\(s(0, 8))-\(s(8, 12))-\(s(12, 16))-\(s(16, 20))-\(s(20, 32))".uppercased()
    }

    /// Copies a prepared book to the device and starts it at the server position.
    @discardableResult
    public func addBook(_ book: ABSBook, chapters: [PreparedChapter], driver: DeviceDriver) async throws -> BookOnDevice {
        // Put back books a Finder sync dropped and clear leftovers first, so this add has the space and
        // doesn't mistake another book's files for junk.
        _ = try repair(driver: driver)
        let server = try? await service.progress(itemId: book.id)
        let added = try driver.addTracks(chapters.map {
            TrackToAdd(source: $0.url, title: $0.title, album: book.title, artist: book.author,
                       trackNumber: $0.chapterIndex + 1, durationMs: UInt32(($0.duration * 1000).rounded()), isAudiobook: true)
        })
        let onDevice = BookOnDevice(
            libraryItemId: book.id, title: book.title, author: book.author, duration: book.duration,
            chapters: zip(chapters, added).map { DeviceChapter(index: $0.chapterIndex, path: $1.path, bookStart: $0.bookStart, duration: $0.duration, title: $0.title) })

        let start = (server?.isFinished == false) ? (server?.currentTime ?? 0) : 0
        if start > 0, let c = onDevice.chapters.last(where: { start >= $0.bookStart }) {
            try driver.writeBookmarks([c.path: UInt32((min(start - c.bookStart, c.duration) * 1000).rounded())])
        }

        var state = store.load()
        state.books.removeAll { $0.libraryItemId == book.id }
        state.books.append(onDevice)
        var snap = state.snapshot ?? SyncSnapshot(stats: [:], pushedPosition: [:], syncedAt: now())
        let fresh = try Self.statsByPath(driver)
        for c in onDevice.chapters { snap.stats[c.path] = fresh[c.path] }
        snap.pushedPosition[book.id] = start
        state.snapshot = snap
        state.bookSyncedAt[book.id] = now()
        try store.save(state)
        return onDevice
    }

    public func removeBook(libraryItemId: String, driver: DeviceDriver) throws {
        var state = store.load()
        guard let book = state.books.first(where: { $0.libraryItemId == libraryItemId }) else { return }
        try driver.removeTracks(paths: book.chapters.map(\.path))
        state.books.removeAll { $0.libraryItemId == libraryItemId }
        for c in book.chapters { state.snapshot?.stats[c.path] = nil }
        state.snapshot?.pushedPosition[libraryItemId] = nil
        state.bookSyncedAt[libraryItemId] = nil
        try store.save(state)
    }

    /// Reads the device, reports listening to ABS, pushes newer server positions back to the device.
    public func run(driver: DeviceDriver, backupDirectory: URL) async throws -> SyncReport {
        var state = store.load()
        let date = now()
        _ = try driver.backupDatabase(to: backupDirectory)
        let repairReport = try repair(driver: driver)
        state = store.load()
        let stats = try Self.statsByPath(driver)

        var results: [BookSyncResult] = [], errors: [String] = []
        var bookmarks: [String: UInt32] = [:]
        var synced: [(BookOnDevice, BookSyncResult, ABSProgress?)] = []

        for book in state.books {
            do {
                let server = try await service.progress(itemId: book.libraryItemId)
                let since = state.bookSyncedAt[book.libraryItemId] ?? state.snapshot?.syncedAt ?? date
                let previous = state.snapshot.map { SyncSnapshot(stats: $0.stats, pushedPosition: $0.pushedPosition, syncedAt: since) }
                let r = SyncPlanner.plan(book: book, stats: stats, previous: previous, server: server, now: date,
                                         newSessionId: { Self.sessionId(libraryItemId: book.libraryItemId, since: since) })
                if let s = r.session { try await service.syncLocalSession(s, deviceName: deviceName) }
                if let p = r.progressToPush { try await service.updateProgress(p) }
                bookmarks.merge(r.bookmarksToWrite) { $1 }
                results.append(r)
                synced.append((book, r, server))
            } catch {
                errors.append("\(book.title): \(error)")
            }
        }

        if !bookmarks.isEmpty { try driver.writeBookmarks(bookmarks) }
        let fresh = bookmarks.isEmpty ? stats : try Self.statsByPath(driver)

        var snap = state.snapshot ?? SyncSnapshot(stats: [:], pushedPosition: [:], syncedAt: date)
        for (book, r, server) in synced {
            for c in book.chapters { snap.stats[c.path] = fresh[c.path] }
            snap.pushedPosition[book.libraryItemId] = r.bookmarksToWrite.isEmpty ? r.devicePosition : (server?.currentTime ?? r.devicePosition)
            state.bookSyncedAt[book.libraryItemId] = date
        }
        if errors.isEmpty { snap.syncedAt = date }
        state.snapshot = snap
        try store.save(state)
        return SyncReport(results: results, errors: errors, date: date, removedOutsideIVox: repairReport.forgotten,
                          repair: repairReport)
    }

    /// Automatic repair, run before every sync and add:
    /// 1. Books iVox added whose tracks are missing from the database (a Finder sync rewrites it without them)
    ///    are registered again from the files still on the iPod, resuming where they were; books whose files
    ///    are gone too are forgotten.
    /// 2. iVox audio files that neither the database nor iVox's records use (an add cut off mid-copy) are deleted.
    public func repair(driver: DeviceDriver) throws -> RepairReport {
        var state = store.load()
        var report = RepairReport()
        let listed = Set(try driver.readTracks().map(\.path))

        for book in state.books {
            let missing = book.chapters.filter { !listed.contains($0.path) }
            guard !missing.isEmpty else { continue }
            if missing.allSatisfy({ driver.fileExists(devicePath: $0.path) }) {
                _ = try driver.addTracks(missing.map { c in
                    TrackToAdd(source: URL(fileURLWithPath: "/dev/null"), title: c.title ?? "\(book.title) – Ch \(c.index + 1)",
                               album: book.title, artist: book.author, trackNumber: c.index + 1,
                               durationMs: UInt32((c.duration * 1000).rounded()), isAudiobook: true, devicePath: c.path)
                })
                // Resume at the last position iVox knew, so the restored book neither jumps back nor looks like listening.
                let fresh = try Self.statsByPath(driver)
                let pos = state.snapshot?.pushedPosition[book.libraryItemId] ?? 0
                var marks: [String: UInt32] = [:]
                if pos > 0, let c = book.chapters.last(where: { pos >= $0.bookStart }), missing.contains(c) {
                    marks[c.path] = UInt32((min(pos - c.bookStart, c.duration) * 1000).rounded())
                    try driver.writeBookmarks(marks)
                }
                let after = marks.isEmpty ? fresh : try Self.statsByPath(driver)
                for c in missing { state.snapshot?.stats[c.path] = after[c.path] }
                report.restored.append(book.title)
            } else {
                state.books.removeAll { $0.libraryItemId == book.libraryItemId }
                for c in book.chapters { state.snapshot?.stats[c.path] = nil }
                state.snapshot?.pushedPosition[book.libraryItemId] = nil
                state.bookSyncedAt[book.libraryItemId] = nil
                report.forgotten.append(book.title)
            }
        }
        if report.didSomething { try store.save(state) }
        report.freedBytes = try driver.removeOrphanedFiles(keeping: Set(state.books.flatMap { $0.chapters.map(\.path) }))
        return report
    }

    static func statsByPath(_ driver: DeviceDriver) throws -> [String: TrackStats] {
        Dictionary(try driver.readStats().map { ($0.path, $0) }, uniquingKeysWith: { $1 })
    }
}
