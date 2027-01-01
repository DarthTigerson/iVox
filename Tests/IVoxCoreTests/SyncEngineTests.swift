import Foundation
import Testing
@testable import IVoxCore

/// In-memory iPod.
final class FakeDriver: DeviceDriver, @unchecked Sendable {
    let kind = DeviceKind.shuffle4G
    let mountURL = URL(fileURLWithPath: "/tmp/fake-ipod")
    var tracks: [DeviceTrack] = []
    var stats: [String: TrackStats] = [:]
    var backups = 0
    var writtenBookmarks: [[String: UInt32]] = []
    var removed: [String] = []
    /// Audio files present on the fake device (paths); addTracks adds, removeTracks deletes.
    var files: Set<String> = []
    var orphanSweeps: [Set<String>] = []

    func capacity() throws -> (total: Int64, free: Int64) { (2_000_000_000, 1_000_000_000) }
    func readTracks() throws -> [DeviceTrack] { tracks }
    func readStats() throws -> [TrackStats] { tracks.map { stats[$0.path] ?? TrackStats(path: $0.path, playCount: 0, skipCount: 0, bookmarkMs: 0) } }
    func backupDatabase(to directory: URL) throws -> URL { backups += 1; return directory }
    func addTracks(_ add: [TrackToAdd]) throws -> [DeviceTrack] {
        let base = files.count
        let new = add.enumerated().map { i, t in
            DeviceTrack(path: t.devicePath ?? "/iPod_Control/Music/F00/IVOX\(base + i).m4a", title: t.title, album: t.album,
                        artist: t.artist, trackNumber: t.trackNumber, durationMs: t.durationMs, isAudiobook: t.isAudiobook)
        }
        tracks += new
        files.formUnion(new.map(\.path))
        return new
    }
    func removeTracks(paths: [String]) throws {
        removed += paths; tracks.removeAll { paths.contains($0.path) }; files.subtract(paths)
    }
    func fileExists(devicePath: String) -> Bool { files.contains(devicePath) }
    func removeOrphanedFiles(keeping: Set<String>) throws -> Int64 {
        orphanSweeps.append(keeping)
        let listed = Set(tracks.map(\.path)).union(keeping)
        let orphans = files.subtracting(listed)
        files.subtract(orphans)
        return Int64(orphans.count * 1000)
    }
    func writeBookmarks(_ b: [String: UInt32]) throws {
        writtenBookmarks.append(b)
        for (p, ms) in b { var s = stats[p] ?? TrackStats(path: p, playCount: 0, skipCount: 0, bookmarkMs: 0); s.bookmarkMs = ms; stats[p] = s }
    }
    func listen(_ path: String, bookmarkMs: UInt32, plays: UInt32 = 0) {
        stats[path] = TrackStats(path: path, playCount: plays, skipCount: 0, bookmarkMs: bookmarkMs)
    }
}

/// In-memory Audiobookshelf.
actor FakeService: ProgressService {
    var server: [String: ABSProgress] = [:]
    var pushed: [ABSProgress] = []
    var sessions: [ListeningSession] = []
    var failProgressFetch = false

    func set(_ p: ABSProgress) { server[p.libraryItemId] = p }
    func setFail(_ f: Bool) { failProgressFetch = f }
    func progress(itemId: String) async throws -> ABSProgress? {
        if failProgressFetch { throw ABSError.http(503) }
        return server[itemId]
    }
    func updateProgress(_ p: ABSProgress) async throws { pushed.append(p); server[p.libraryItemId] = p }
    func syncLocalSession(_ s: ListeningSession, deviceName: String) async throws {
        sessions.removeAll { $0.id == s.id }   // same id updates, like ABS
        sessions.append(s)
    }
}

private func makeBook() -> (ABSBook, [PreparedChapter]) {
    let chapters = (0..<3).map { ABSChapter(id: $0, start: Double($0) * 600, end: Double($0 + 1) * 600, title: "C\($0 + 1)") }
    let book = ABSBook(id: "li_1", title: "Book", author: "Author", duration: 1800, chapters: chapters, audioFiles: [], sizeBytes: 1)
    let prepared = (0..<3).map { PreparedChapter(chapterIndex: $0, title: "Book – Ch \($0 + 1)", url: URL(fileURLWithPath: "/tmp/c\($0).m4a"),
                                                 bookStart: Double($0) * 600, duration: 600) }
    return (book, prepared)
}

private func tempStore() -> StateStore {
    StateStore(url: FileManager.default.temporaryDirectory.appendingPathComponent("ivox-state-\(UUID().uuidString).json"))
}

private let clock = Date(timeIntervalSince1970: 1_800_000_000)

@Test func addBookStartsAtServerPosition() async throws {
    let driver = FakeDriver(), service = FakeService(), store = tempStore()
    await service.set(ABSProgress(libraryItemId: "li_1", currentTime: 700, duration: 1800, progress: 0.39, isFinished: false, lastUpdate: 1))
    let engine = SyncEngine(store: store, service: service, deviceName: "iPod shuffle", now: { clock })
    let (book, chapters) = makeBook()
    let onDevice = try await engine.addBook(book, chapters: chapters, driver: driver)
    #expect(onDevice.chapters.count == 3)
    #expect(driver.tracks.allSatisfy { $0.isAudiobook })
    #expect(driver.writtenBookmarks.last == [driver.tracks[1].path: 100_000])
    #expect(store.load().books.map(\.libraryItemId) == ["li_1"])
    #expect(store.load().snapshot?.pushedPosition["li_1"] == 700)
}

@Test func syncPushesListeningAndIsIdempotent() async throws {
    let driver = FakeDriver(), service = FakeService(), store = tempStore()
    let engine = SyncEngine(store: store, service: service, deviceName: "iPod shuffle", now: { clock })
    let (book, chapters) = makeBook()
    _ = try await engine.addBook(book, chapters: chapters, driver: driver)

    driver.listen(driver.tracks[0].path, bookmarkMs: 0, plays: 1)
    driver.listen(driver.tracks[1].path, bookmarkMs: 120_000)
    let report = try await engine.run(driver: driver, backupDirectory: URL(fileURLWithPath: "/tmp"))
    #expect(driver.backups >= 1)
    #expect(report.results.first?.listened == 720)
    #expect(await service.pushed.last?.currentTime == 720)
    #expect(await service.sessions.count == 1)
    #expect(await service.sessions.first?.timeListening == 720)

    let again = try await engine.run(driver: driver, backupDirectory: URL(fileURLWithPath: "/tmp"))
    #expect(again.results.first?.listened == 0)
    #expect(await service.sessions.count == 1)
    #expect(await service.pushed.count == 1)
}

@Test func failedServerFetchIsRetriedNextSyncWithoutDoubleCounting() async throws {
    let driver = FakeDriver(), service = FakeService(), store = tempStore()
    let engine = SyncEngine(store: store, service: service, deviceName: "iPod shuffle", now: { clock })
    let (book, chapters) = makeBook()
    _ = try await engine.addBook(book, chapters: chapters, driver: driver)
    driver.listen(driver.tracks[0].path, bookmarkMs: 300_000)

    await service.setFail(true)
    let failed = try await engine.run(driver: driver, backupDirectory: URL(fileURLWithPath: "/tmp"))
    #expect(failed.errors.count == 1)
    #expect(await service.sessions.isEmpty)

    await service.setFail(false)
    let ok = try await engine.run(driver: driver, backupDirectory: URL(fileURLWithPath: "/tmp"))
    #expect(ok.errors.isEmpty)
    #expect(ok.results.first?.listened == 300)
    #expect(await service.sessions.count == 1)
}

@Test func sessionIdIsStableForTheSameSyncWindow() {
    let a = SyncEngine.sessionId(libraryItemId: "li_1", since: Date(timeIntervalSince1970: 5))
    let b = SyncEngine.sessionId(libraryItemId: "li_1", since: Date(timeIntervalSince1970: 5))
    let c = SyncEngine.sessionId(libraryItemId: "li_1", since: Date(timeIntervalSince1970: 6))
    #expect(a == b)
    #expect(a != c)
    #expect(UUID(uuidString: a) != nil)
}

@Test func removeBookDeletesTracksAndState() async throws {
    let driver = FakeDriver(), service = FakeService(), store = tempStore()
    let engine = SyncEngine(store: store, service: service, deviceName: "iPod shuffle", now: { clock })
    let (book, chapters) = makeBook()
    _ = try await engine.addBook(book, chapters: chapters, driver: driver)
    try engine.removeBook(libraryItemId: "li_1", driver: driver)
    #expect(driver.tracks.isEmpty)
    #expect(store.load().books.isEmpty)
}

/// A Finder sync rewrites the database without iVox's tracks but leaves the files. Pressing Sync repairs it:
/// the book is registered again at its old paths and resumes where it was.
@Test func syncRestoresBooksAFinderSyncDropped() async throws {
    let driver = FakeDriver(), service = FakeService(), store = tempStore()
    let engine = SyncEngine(store: store, service: service, deviceName: "iPod shuffle", now: { clock })
    let (book, chapters) = makeBook()
    let added = try await engine.addBook(book, chapters: chapters, driver: driver)
    driver.listen(added.chapters[1].path, bookmarkMs: 120_000)
    _ = try await engine.run(driver: driver, backupDirectory: FileManager.default.temporaryDirectory)   // device at 720 s

    driver.tracks = []; driver.stats = [:]          // Finder wrote an empty database; files stay
    let report = try await engine.run(driver: driver, backupDirectory: FileManager.default.temporaryDirectory)
    #expect(report.repair.restored == ["Book"])
    #expect(report.repair.forgotten.isEmpty)
    #expect(driver.tracks.map(\.path) == added.chapters.map(\.path))
    #expect(driver.tracks.map(\.title) == ["Book – Ch 1", "Book – Ch 2", "Book – Ch 3"])
    #expect(driver.stats[added.chapters[1].path]?.bookmarkMs == 120_000)   // resumes where it was
    #expect(store.load().books.map(\.libraryItemId) == ["li_1"])
    #expect(report.totalListened == 0)                                       // repair isn't listening
}

/// If the files are gone too, the book is forgotten instead of reported as on the iPod.
@Test func syncForgetsBooksWhoseFilesAreGone() async throws {
    let driver = FakeDriver(), service = FakeService(), store = tempStore()
    let engine = SyncEngine(store: store, service: service, deviceName: "iPod shuffle", now: { clock })
    let (book, chapters) = makeBook()
    _ = try await engine.addBook(book, chapters: chapters, driver: driver)
    driver.tracks = []; driver.files = []
    let report = try await engine.run(driver: driver, backupDirectory: FileManager.default.temporaryDirectory)
    #expect(report.repair.forgotten == ["Book"])
    #expect(report.removedOutsideIVox == ["Book"])
    #expect(store.load().books.isEmpty)
    #expect(report.results.isEmpty)
}

/// Leftover files nobody uses are cleaned on Sync, but a book's files are always kept.
@Test func syncCleansLeftoversButKeepsBooks() async throws {
    let driver = FakeDriver(), service = FakeService(), store = tempStore()
    let engine = SyncEngine(store: store, service: service, deviceName: "iPod shuffle", now: { clock })
    let (book, chapters) = makeBook()
    let added = try await engine.addBook(book, chapters: chapters, driver: driver)
    driver.files.insert("/iPod_Control/Music/F01/IVOX0099.m4a")
    let report = try await engine.run(driver: driver, backupDirectory: FileManager.default.temporaryDirectory)
    #expect(report.repair.freedBytes == 1000)
    #expect(driver.files == Set(added.chapters.map(\.path)))
    #expect(driver.orphanSweeps.last == Set(added.chapters.map(\.path)))
}
