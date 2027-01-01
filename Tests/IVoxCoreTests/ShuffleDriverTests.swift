import Foundation
import Testing
@testable import IVoxCore

/// Records what it was asked to say and writes a tiny placeholder file instead of real speech.
final class FakeSpeech: SpeechSynthesizer, @unchecked Sendable {
    private let lock = NSLock()
    private var _spoken: [(String, String)] = []
    var spoken: [(text: String, file: String)] { lock.withLock { _spoken.map { ($0.0, $0.1) } } }

    func synthesize(_ text: String, to url: URL) throws {
        lock.withLock { _spoken.append((text, url.lastPathComponent)) }
        try Data("RIFF".utf8).write(to: url)
    }
}

/// A temp directory laid out like a shuffle volume. Never under /Volumes.
struct FakeVolume {
    let root: URL
    let fm = FileManager.default

    init(withRealDatabase: Bool = false, musicDirs: Int = 3) throws {
        root = fm.temporaryDirectory.appendingPathComponent("ivox-fake-ipod-\(UUID().uuidString)")
        precondition(!root.path.hasPrefix("/Volumes"))
        try fm.createDirectory(at: root.appendingPathComponent("iPod_Control/iTunes"), withIntermediateDirectories: true)
        for i in 0..<musicDirs {
            try fm.createDirectory(at: root.appendingPathComponent(String(format: "iPod_Control/Music/F%02d", i)),
                                   withIntermediateDirectories: true)
        }
        if withRealDatabase {
            for name in ["iTunesSD", "iTunesStats", "iTunesDB", "iTunesPState"] {
                try fm.copyItem(at: Fixture.url(name), to: url("iPod_Control/iTunes/\(name)"))
            }
            try Data(count: 1000).write(to: url("iPod_Control/Music/F01/YWPV.m4b"))
        }
    }

    func url(_ rel: String) -> URL { root.appendingPathComponent(rel) }
    func exists(_ rel: String) -> Bool { fm.fileExists(atPath: url(rel).path) }
    func database() throws -> ShuffleDatabase { try ITunesSD.decode(Data(contentsOf: url("iPod_Control/iTunes/iTunesSD"))) }
    func stats() throws -> [ShuffleStatEntry] { try ITunesStats.read(from: url("iPod_Control/iTunes/iTunesStats")) }

    /// A source audio file outside the volume.
    func source(_ name: String, bytes: Int = 2048) throws -> URL {
        let dir = root.deletingLastPathComponent().appendingPathComponent("ivox-src-\(UUID().uuidString)")
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let u = dir.appendingPathComponent(name)
        try Data(repeating: 0xAB, count: bytes).write(to: u)
        return u
    }
}

private func chapter(_ v: FakeVolume, _ n: Int, book: String = "Café Über 日本語", ext: String = "m4a") throws -> TrackToAdd {
    TrackToAdd(source: try v.source("ch\(n).\(ext)"), title: "\(book) – Ch \(n): Kapitel \(n)", album: book,
               artist: "Zoë Author", trackNumber: n, durationMs: UInt32(60_000 * n), isAudiobook: true)
}

@Test func testInitRejectsNonIPod() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("not-ipod-\(UUID())")
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    #expect(throws: DeviceError.notAnIPod) { try ShuffleDriver(mountURL: dir) }
}

@Test func testDetectFindsShuffleVolumes() throws {
    let real = try FakeVolume(withRealDatabase: true)
    let empty = try FakeVolume()
    #expect(ShuffleDriver.detect(in: [real.root, empty.root]) == [real.root])
}

@Test func testIPodVolumeFindsAnyIPodButNotOtherDisks() throws {
    let shuffle = try FakeVolume(withRealDatabase: true)
    let otherIPod = try FakeVolume()   // iPod_Control but no shuffle database, like a nano 7G
    let disk = FileManager.default.temporaryDirectory.appendingPathComponent("not-ipod-\(UUID())")
    try FileManager.default.createDirectory(at: disk, withIntermediateDirectories: true)
    #expect(IPodVolume.detect(in: [shuffle.root, otherIPod.root, disk]) == [shuffle.root, otherIPod.root])
    #expect(ShuffleDriver.detect(in: [otherIPod.root]).isEmpty)
}

@Test func testAddTracksCopiesFilesAndReadsBack() throws {
    let v = try FakeVolume()
    let speech = FakeSpeech()
    let driver = try ShuffleDriver(mountURL: v.root, speech: speech)
    let added = try driver.addTracks([try chapter(v, 1), try chapter(v, 2, ext: "mp3")])

    #expect(added.map(\.path) == ["/iPod_Control/Music/F00/IVOX0001.m4a", "/iPod_Control/Music/F01/IVOX0002.mp3"])
    #expect(v.exists("iPod_Control/Music/F00/IVOX0001.m4a"))
    #expect(v.exists("iPod_Control/Music/F01/IVOX0002.mp3"))

    let tracks = try driver.readTracks()
    #expect(tracks == added)
    #expect(tracks[0].title == "Café Über 日本語 – Ch 1: Kapitel 1")   // Unicode title intact
    #expect(tracks[0].album == "Café Über 日本語")
    #expect(tracks[0].artist == "Zoë Author")
    #expect(tracks[1].trackNumber == 2 && tracks[1].durationMs == 120_000 && tracks[1].isAudiobook)

    let db = try v.database()
    #expect(db.header.voiceOverEnabled)
    #expect(db.tracks.map(\.fileType) == [.aac, .mp3])
    for t in db.tracks {
        #expect(t.rememberPosition && !t.dontSkipOnShuffle && t.isAudiobook)
        #expect(v.exists("iPod_Control/Speakable/Tracks/\(Speakable.fileName(for: t.dbid))"))
    }
    // Master first (all tracks, dbid 0 = built-in "All songs" voice), then one audiobook playlist for the book.
    #expect(db.playlists.count == 2)
    #expect(db.playlists[0].kind == .master && db.playlists[0].dbid == 0)
    #expect(db.playlists[1].kind == .audiobook && db.playlists[1].trackIndices == [0, 1])
    #expect(v.exists("iPod_Control/Speakable/Playlists/\(Speakable.fileName(for: db.playlists[1].dbid))"))
    #expect(speech.spoken.map(\.text).contains("Café Über 日本語"))
    #expect(try v.stats().count == 2)

    // A second add to the same book appends to its playlist.
    _ = try driver.addTracks([try chapter(v, 3)])
    let db2 = try v.database()
    #expect(db2.playlists.count == 2 && db2.playlists[1].trackIndices == [0, 1, 2])
    #expect(try driver.readTracks().last?.path == "/iPod_Control/Music/F02/IVOX0003.m4a")
}

@Test func testMusicTracksGoToMasterPlaylist() throws {
    let v = try FakeVolume()
    let driver = try ShuffleDriver(mountURL: v.root, speech: FakeSpeech())
    var song = try chapter(v, 1, ext: "mp3"); song.isAudiobook = false
    _ = try driver.addTracks([song, try chapter(v, 2)])
    let db = try v.database()
    #expect(db.tracks[0].dontSkipOnShuffle && !db.tracks[0].rememberPosition)
    #expect(db.playlists.first?.kind == .master && db.playlists.first?.trackIndices == [0, 1])
    #expect(db.playlists.contains { $0.kind == .audiobook && $0.trackIndices == [1] })
}

@Test func testAddToRealDatabasePreservesExisting() throws {
    let v = try FakeVolume(withRealDatabase: true)
    let driver = try ShuffleDriver(mountURL: v.root, speech: FakeSpeech())
    let before = try v.database()

    let existing = try driver.readTracks()
    #expect(existing.count == 1)
    #expect(existing[0].path == "/iPod_Control/Music/F01/YWPV.m4b")
    #expect(existing[0].title == "Rebirth")          // from the Apple-written iTunesDB
    #expect(existing[0].artist == "Sarah Hawke")
    #expect(existing[0].isAudiobook)

    _ = try driver.addTracks([try chapter(v, 1)])
    let db = try v.database()
    #expect(db.tracks.count == 2)
    #expect(db.tracks[0] == before.tracks[0])          // chapters, ids, flags untouched
    #expect(db.playlists[1].dbid == before.playlists[0].dbid && db.playlists[1].trackIndices == [0])
    let stats = try v.stats()
    #expect(stats.count == 2 && stats[0].bookmarkMs == 33_292 && stats[1] == .empty)
    #expect(try driver.readTracks()[0].title == "Rebirth")
}

@Test func testReadStatsFromHandWrittenFile() throws {
    let v = try FakeVolume()
    let driver = try ShuffleDriver(mountURL: v.root, speech: FakeSpeech())
    let added = try driver.addTracks([try chapter(v, 1), try chapter(v, 2)])
    try ITunesStats.encode([
        ShuffleStatEntry(bookmarkMs: 5_000, playCount: 2, skipCount: 1, lastPlayed: 9),
        ShuffleStatEntry(bookmarkMs: 70_000, playCount: 0, skipCount: 0, lastPlayed: 0),
    ]).write(to: v.url("iPod_Control/iTunes/iTunesStats"))

    let stats = try driver.readStats()
    #expect(stats == [
        TrackStats(path: added[0].path, playCount: 2, skipCount: 1, bookmarkMs: 5_000),
        TrackStats(path: added[1].path, playCount: 0, skipCount: 0, bookmarkMs: 70_000),
    ])

    try FileManager.default.removeItem(at: v.url("iPod_Control/iTunes/iTunesStats"))
    #expect(try driver.readStats().map(\.playCount) == [0, 0])   // missing file → zeros
}

@Test func testRemoveTracksDeletesFilesAndEntries() throws {
    let v = try FakeVolume(withRealDatabase: true)
    let driver = try ShuffleDriver(mountURL: v.root, speech: FakeSpeech())
    let added = try driver.addTracks([try chapter(v, 1), try chapter(v, 2)])
    var stats = try v.stats()
    stats[2].bookmarkMs = 777
    try ITunesStats.encode(stats).write(to: v.url("iPod_Control/iTunes/iTunesStats"))
    let removedDbid = try v.database().tracks[1].dbid

    try driver.removeTracks(paths: [added[0].path, "/iPod_Control/Music/F01/YWPV.m4b"])

    #expect(!v.exists("iPod_Control/Music/F00/IVOX0001.m4a"))
    #expect(!v.exists("iPod_Control/Music/F01/YWPV.m4b"))
    #expect(!v.exists("iPod_Control/Speakable/Tracks/\(Speakable.fileName(for: removedDbid))"))
    #expect(!v.exists("iPod_Control/iTunes/iTunesPState"))   // stale track index → let the iPod recreate it
    #expect(try driver.readTracks().map(\.path) == [added[1].path])
    let db = try v.database()
    #expect(db.playlists.count == 2 && db.playlists[1].trackIndices == [0])
    #expect(try v.stats() == [ShuffleStatEntry(bookmarkMs: 777, playCount: 0, skipCount: 0, lastPlayed: 0)])
}

@Test func testBackupDatabaseCopiesFolder() throws {
    let v = try FakeVolume(withRealDatabase: true)
    let driver = try ShuffleDriver(mountURL: v.root, speech: FakeSpeech())
    let dest = v.root.deletingLastPathComponent().appendingPathComponent("ivox-backups-\(UUID())")
    let folder = try driver.backupDatabase(to: dest)
    #expect(folder.path.hasPrefix(dest.path))
    for name in ["iTunesSD", "iTunesStats", "iTunesDB", "iTunesPState"] {
        #expect(try Data(contentsOf: folder.appendingPathComponent("iTunes/\(name)")) == Fixture.data(name))
    }
    let second = try driver.backupDatabase(to: dest)
    #expect(second != folder)
}

@Test func testAutomaticBackupBeforeEveryWrite() throws {
    let v = try FakeVolume(withRealDatabase: true)
    let dest = v.root.deletingLastPathComponent().appendingPathComponent("ivox-autobackups-\(UUID())")
    let driver = try ShuffleDriver(mountURL: v.root, speech: FakeSpeech(), backupDirectory: dest)
    _ = try driver.addTracks([try chapter(v, 1)])
    let backups = try FileManager.default.contentsOfDirectory(atPath: dest.path)
    #expect(backups.count == 1)
    #expect(try Data(contentsOf: dest.appendingPathComponent(backups[0]).appendingPathComponent("iTunes/iTunesSD"))
            == Fixture.data("iTunesSD"))
}

@Test func testWriteBookmarksRoundTrip() throws {
    let v = try FakeVolume(withRealDatabase: true)
    let driver = try ShuffleDriver(mountURL: v.root, speech: FakeSpeech())
    let added = try driver.addTracks([try chapter(v, 1), try chapter(v, 2)])
    try driver.writeBookmarks([added[1].path: 42_000, "/iPod_Control/Music/F01/YWPV.m4b": 1_000, "/nope.mp3": 5])
    let stats = try driver.readStats()
    #expect(stats.map(\.bookmarkMs) == [1_000, 0, 42_000])
    #expect(try v.database().tracks.map(\.bookmarkMs) == [1_000, 0, 42_000])
}

@Test func testSpeakableFileNameMatchesDbidHex() {
    // Real track dbid (bytes 06 e3 10 f1 3d 6e a0 47 in iTunesSD) → u64 LE hex, 16 digits.
    #expect(Speakable.fileName(for: 5_161_246_385_283_064_582) == "47A06E3DF110E306.wav")   // as Finder names it on the real device
    #expect(Speakable.fileName(for: 1) == "0000000000000001.wav")
}

@Test func testSaySynthesizerWritesWav() throws {
    guard FileManager.default.isExecutableFile(atPath: "/usr/bin/say") else { return }
    let out = FileManager.default.temporaryDirectory.appendingPathComponent("ivox-say-\(UUID()).wav")
    try SaySpeechSynthesizer().synthesize("Chapter one", to: out)
    let data = try Data(contentsOf: out)
    #expect(data.prefix(4) == Data("RIFF".utf8))
    #expect(data.count > 1000)
}


/// Regression (hardware, 2026-12-31): adding to Apple's audiobook-only database kept Apple's header version
/// 0x02010001 (which implies Apple's 0x48-byte hphs) but wrote libgpod's short hphs and no master playlist.
/// The shuffle froze and only announced the first playlist. Written databases must be libgpod/nims11-consistent.
@Test func testWrittenDatabaseIsLibgpodConsistent() throws {
    let v = try FakeVolume(withRealDatabase: true)
    let driver = try ShuffleDriver(mountURL: v.root, speech: FakeSpeech())
    _ = try driver.addTracks([try chapter(v, 1)])
    let data = try Data(contentsOf: v.url("iPod_Control/iTunes/iTunesSD"))
    let db = try ITunesSD.decode(data)

    #expect(db.header.version == 0x0200_0003)
    #expect(db.playlists.first?.kind == .master)
    #expect(db.playlists.first?.trackIndices == [0, 1])            // master lists every track
    #expect(db.playlists.dropFirst().allSatisfy { $0.kind == .audiobook })

    // hphs: short layout, counts per libgpod: non-podcast 0xFFFF (no podcasts), master 1, non-audiobook n-audiobooks.
    let hphs = Int(data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 0x28, as: UInt32.self) })
    func u16(_ o: Int) -> UInt16 { data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: hphs + o, as: UInt16.self) } }
    func u32(_ o: Int) -> UInt32 { data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: hphs + o, as: UInt32.self) } }
    #expect(u32(4) == UInt32(0x14 + 4 * 3))
    #expect(u16(8) == 3)
    #expect(u16(0x0C) == 0xFFFF)
    #expect(u16(0x0E) == 1)
    #expect(u16(0x10) == 1)
}

@Test func testOrphanedFilesAreCleanedButKeptPathsSurvive() throws {
    let v = try FakeVolume(withRealDatabase: true)
    let driver = try ShuffleDriver(mountURL: v.root, speech: FakeSpeech())
    let kept = try driver.addTracks([try chapter(v, 1)])
    // Leftovers of an add that was cut off (app quit mid-copy): files the database never listed.
    // (`._` AppleDouble companions are real files on the iPod's FAT volume, but APFS folds them into xattrs,
    //  so they can't be staged here; orphanedFiles() matches them by their base name.)
    try Data(count: 4000).write(to: v.url("iPod_Control/Music/F01/IVOX0002.m4a"))
    try Data(count: 4000).write(to: v.url("iPod_Control/Music/F02/IVOX0003.m4a"))
    try Data(count: 10).write(to: v.url("iPod_Control/Music/F02/OTHER.mp3"))          // not ours: never touched

    let names = try driver.orphanedFiles().map(\.lastPathComponent).sorted()
    #expect(names == ["IVOX0002.m4a", "IVOX0003.m4a"])
    let freed = try driver.removeOrphanedFiles(keeping: ["/iPod_Control/Music/F02/IVOX0003.m4a"])
    #expect(freed == 4000)
    #expect(!v.exists("iPod_Control/Music/F01/IVOX0002.m4a"))
    #expect(v.exists("iPod_Control/Music/F02/IVOX0003.m4a"))                        // kept: iVox still owns it
    #expect(v.exists("iPod_Control/Music/F01/YWPV.m4b"))
    #expect(v.exists("iPod_Control/Music/F02/OTHER.mp3"))
    #expect(try driver.readTracks().map(\.path).contains(kept[0].path))
}

@Test func testAddTracksRegistersFilesAlreadyOnTheDevice() throws {
    let v = try FakeVolume(withRealDatabase: true)
    let driver = try ShuffleDriver(mountURL: v.root, speech: FakeSpeech())
    try Data(count: 4000).write(to: v.url("iPod_Control/Music/F02/IVOX0007.m4a"))
    let t = TrackToAdd(source: URL(fileURLWithPath: "/dev/null"), title: "Book – Ch 1", album: "Book", artist: "A",
                       trackNumber: 1, durationMs: 60_000, isAudiobook: true, devicePath: "/iPod_Control/Music/F02/IVOX0007.m4a")
    let added = try driver.addTracks([t])
    #expect(added.map(\.path) == ["/iPod_Control/Music/F02/IVOX0007.m4a"])
    #expect(try driver.readTracks().map(\.path).contains("/iPod_Control/Music/F02/IVOX0007.m4a"))
    #expect(try driver.orphanedFiles().isEmpty)
    // Missing on the device → refuses instead of registering a ghost track.
    var bad = t; bad.devicePath = "/iPod_Control/Music/F00/IVOX0999.m4a"
    #expect(throws: DeviceError.self) { try driver.addTracks([bad]) }
}
