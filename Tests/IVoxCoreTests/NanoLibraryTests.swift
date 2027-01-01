import Foundation
import SQLite3
import Testing
@testable import IVoxCore

/// A fake nano volume with the columns NanoLibrary reads (real devices have many more).
private struct FakeNano {
    let root: URL
    var itlp: URL { root.appendingPathComponent(NanoLibrary.itlpPath) }

    init() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("ivox-fake-nano-\(UUID().uuidString)")
        precondition(!root.path.hasPrefix("/Volumes"))
        try FileManager.default.createDirectory(at: itlp, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: root.appendingPathComponent("iPod_Control/Music/F00"), withIntermediateDirectories: true)
    }

    func exec(_ db: String, _ sql: String) throws {
        var h: OpaquePointer?
        guard sqlite3_open(itlp.appendingPathComponent(db).path, &h) == SQLITE_OK else { throw NanoLibraryError.sqlite("open") }
        defer { sqlite3_close(h) }
        guard sqlite3_exec(h, sql, nil, nil, nil) == SQLITE_OK else { throw NanoLibraryError.sqlite(String(cString: sqlite3_errmsg(h))) }
    }
}

@Test func testNanoLibraryJoinsItemsLocationsAndStats() throws {
    let nano = try FakeNano()
    try nano.exec("Library.itdb", """
        CREATE TABLE item (pid INTEGER PRIMARY KEY, title TEXT, album TEXT, artist TEXT, total_time_ms REAL,
          is_audio_book INTEGER, remember_bookmark INTEGER, physical_order INTEGER);
        INSERT INTO item VALUES (20, 'Chapter 2', 'Book', 'Zoë', 120000, 1, 1, 2);
        INSERT INTO item VALUES (10, 'Chapter 1', 'Book', 'Zoë', 60000, 1, 1, 1);
        INSERT INTO item VALUES (30, 'A Song', NULL, NULL, 1000, 0, 0, 3);
        """)
    try nano.exec("Locations.itdb", """
        CREATE TABLE base_location (id INTEGER PRIMARY KEY, path TEXT);
        CREATE TABLE location (item_pid INTEGER, sub_id INTEGER DEFAULT 0, base_location_id INTEGER, location TEXT, file_size INTEGER);
        INSERT INTO base_location VALUES (1, 'iPod_Control/Music');
        INSERT INTO location VALUES (10, 0, 1, 'F00/AAAA.m4a', 1234);
        INSERT INTO location VALUES (20, 0, 1, 'F00/BBBB.m4a', 5678);
        """)
    try nano.exec("Dynamic.itdb", """
        CREATE TABLE item_stats (item_pid INTEGER PRIMARY KEY, bookmark_time_ms REAL, play_count_user INTEGER,
          skip_count_user INTEGER, date_played INTEGER);
        INSERT INTO item_stats VALUES (10, 45000, 2, 1, 700000000);
        INSERT INTO item_stats VALUES (20, NULL, 0, 0, 0);
        """)

    let items = try NanoLibrary.read(volume: nano.root)
    #expect(items.map(\.pid) == [10, 20, 30])
    #expect(items[0] == NanoItem(pid: 10, title: "Chapter 1", album: "Book", artist: "Zoë", durationMs: 60000,
                                 isAudiobook: true, rememberBookmark: true, path: "iPod_Control/Music/F00/AAAA.m4a",
                                 fileSize: 1234, bookmarkMs: 45000, playCount: 2, skipCount: 1,
                                 lastPlayed: Date(timeIntervalSinceReferenceDate: 700000000)))
    #expect(items[1].bookmarkMs == nil && items[1].lastPlayed == nil && items[1].path == "iPod_Control/Music/F00/BBBB.m4a")
    #expect(items[2].path == nil && !items[2].isAudiobook)
}

@Test func testNanoLibraryReadsAnEmptyLibraryWithoutOptionalFiles() throws {
    let nano = try FakeNano()
    try nano.exec("Library.itdb", "CREATE TABLE item (pid INTEGER PRIMARY KEY, title TEXT, album TEXT, artist TEXT, total_time_ms REAL, is_audio_book INTEGER, remember_bookmark INTEGER, physical_order INTEGER);")
    #expect(try NanoLibrary.read(volume: nano.root).isEmpty)
}

@Test func testNanoLibraryNeverWritesToTheVolume() throws {
    let nano = try FakeNano()
    try nano.exec("Library.itdb", "CREATE TABLE item (pid INTEGER PRIMARY KEY, title TEXT, album TEXT, artist TEXT, total_time_ms REAL, is_audio_book INTEGER, remember_bookmark INTEGER, physical_order INTEGER);")
    let before = try FileManager.default.contentsOfDirectory(atPath: nano.itlp.path).sorted()
    let modified = try FileManager.default.attributesOfItem(atPath: nano.itlp.appendingPathComponent("Library.itdb").path)[.modificationDate] as? Date
    _ = try NanoLibrary.read(volume: nano.root)
    #expect(try FileManager.default.contentsOfDirectory(atPath: nano.itlp.path).sorted() == before)   // no -journal / -wal / -shm
    #expect(try FileManager.default.attributesOfItem(atPath: nano.itlp.appendingPathComponent("Library.itdb").path)[.modificationDate] as? Date == modified)
}

@Test func testNanoLibraryReportsMissingLibrary() throws {
    let nano = try FakeNano()
    #expect(throws: NanoLibraryError.missingDatabase("Library.itdb")) { try NanoLibrary.read(volume: nano.root) }
}

@Test func testIPodModelDetection() throws {
    let nano = try FakeNano()
    try nano.exec("Library.itdb", "CREATE TABLE item (pid INTEGER PRIMARY KEY);")
    #expect(IPodVolume.model(of: nano.root) == .nano)
    let shuffle = try FakeVolume(withRealDatabase: true)
    #expect(IPodVolume.model(of: shuffle.root) == .shuffle4G)
    let bare = try FakeVolume()
    #expect(IPodVolume.model(of: bare.root) == .unknown)
}
