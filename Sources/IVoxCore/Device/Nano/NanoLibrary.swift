import Foundation
import SQLite3

/// One track on an iPod nano 6G/7G, joined from the `iTunes Library.itlp` SQLite databases.
public struct NanoItem: Equatable, Sendable {
    public var pid: Int64
    public var title: String
    public var album: String?
    public var artist: String?
    public var durationMs: Double
    public var isAudiobook: Bool
    public var rememberBookmark: Bool
    /// Path of the audio file relative to the volume root, e.g. `iPod_Control/Music/F03/ABCD.m4a`.
    public var path: String?
    public var fileSize: Int64
    /// Listening position saved by the iPod (Dynamic.itdb `item_stats.bookmark_time_ms`).
    public var bookmarkMs: Double?
    public var playCount: Int
    public var skipCount: Int
    public var lastPlayed: Date?

    public init(pid: Int64, title: String, album: String? = nil, artist: String? = nil, durationMs: Double = 0,
                isAudiobook: Bool = false, rememberBookmark: Bool = false, path: String? = nil, fileSize: Int64 = 0,
                bookmarkMs: Double? = nil, playCount: Int = 0, skipCount: Int = 0, lastPlayed: Date? = nil) {
        self.pid = pid; self.title = title; self.album = album; self.artist = artist; self.durationMs = durationMs
        self.isAudiobook = isAudiobook; self.rememberBookmark = rememberBookmark; self.path = path; self.fileSize = fileSize
        self.bookmarkMs = bookmarkMs; self.playCount = playCount; self.skipCount = skipCount; self.lastPlayed = lastPlayed
    }
}

public enum NanoLibraryError: Error, Equatable {
    case missingDatabase(String)
    case sqlite(String)
}

/// Reads the nano's SQLite library (read-only). The nano 6G/7G keeps its real library in
/// `iPod_Control/iTunes/iTunes Library.itlp/*.itdb`; `iTunesCDB` is a compressed legacy copy.
///
/// Databases are opened with `mode=ro&immutable=1`, so SQLite never creates journal, WAL or lock files —
/// nothing is written to the iPod.
public enum NanoLibrary {
    public static let itlpPath = "iPod_Control/iTunes/iTunes Library.itlp"

    /// Dates in these databases count seconds from 2001-01-01, like `Date(timeIntervalSinceReferenceDate:)`.
    static func date(_ seconds: Int64) -> Date? { seconds > 0 ? Date(timeIntervalSinceReferenceDate: TimeInterval(seconds)) : nil }

    public static func read(volume: URL) throws -> [NanoItem] {
        try read(itlp: volume.appendingPathComponent(itlpPath))
    }

    public static func read(itlp: URL) throws -> [NanoItem] {
        let library = try Database(itlp.appendingPathComponent("Library.itdb"))
        var items: [Int64: NanoItem] = [:]
        var order: [Int64] = []
        try library.each("SELECT pid, title, album, artist, total_time_ms, is_audio_book, remember_bookmark FROM item ORDER BY physical_order, pid") { row in
            let pid = row.int(0)
            items[pid] = NanoItem(pid: pid, title: row.text(1) ?? "", album: row.text(2), artist: row.text(3),
                                  durationMs: row.double(4), isAudiobook: row.int(5) != 0, rememberBookmark: row.int(6) != 0)
            order.append(pid)
        }

        // Locations and stats are optional: a freshly restored nano may not have every file yet.
        if let locations = try? Database(itlp.appendingPathComponent("Locations.itdb")) {
            var bases: [Int64: String] = [:]
            try? locations.each("SELECT id, path FROM base_location") { bases[$0.int(0)] = $0.text(1) }
            try locations.each("SELECT item_pid, base_location_id, location, file_size FROM location WHERE sub_id = 0") { row in
                let pid = row.int(0)
                guard items[pid] != nil, let file = row.text(2) else { return }
                let base = bases[row.int(1)].map { $0.hasSuffix("/") ? $0 : $0 + "/" } ?? ""
                items[pid]?.path = base + file
                items[pid]?.fileSize = row.int(3)
            }
        }
        if let dynamic = try? Database(itlp.appendingPathComponent("Dynamic.itdb")) {
            try dynamic.each("SELECT item_pid, bookmark_time_ms, play_count_user, skip_count_user, date_played FROM item_stats") { row in
                let pid = row.int(0)
                guard items[pid] != nil else { return }
                items[pid]?.bookmarkMs = row.isNull(1) ? nil : row.double(1)
                items[pid]?.playCount = Int(row.int(2))
                items[pid]?.skipCount = Int(row.int(3))
                items[pid]?.lastPlayed = date(row.int(4))
            }
        }
        return order.compactMap { items[$0] }
    }
}

/// Minimal read-only SQLite wrapper.
final class Database {
    private var handle: OpaquePointer?

    init(_ url: URL) throws {
        guard FileManager.default.fileExists(atPath: url.path) else { throw NanoLibraryError.missingDatabase(url.lastPathComponent) }
        var components = URLComponents(url: url, resolvingAgainstBaseURL: false)!
        components.scheme = "file"
        components.queryItems = [URLQueryItem(name: "mode", value: "ro"), URLQueryItem(name: "immutable", value: "1")]
        let uri = components.string ?? "file:\(url.path)?mode=ro&immutable=1"
        guard sqlite3_open_v2(uri, &handle, SQLITE_OPEN_READONLY | SQLITE_OPEN_URI, nil) == SQLITE_OK else {
            let message = handle.map { String(cString: sqlite3_errmsg($0)) } ?? "open failed"
            sqlite3_close(handle)
            throw NanoLibraryError.sqlite(message)
        }
    }

    deinit { sqlite3_close(handle) }

    struct Row {
        let statement: OpaquePointer
        func int(_ i: Int32) -> Int64 { sqlite3_column_int64(statement, i) }
        func double(_ i: Int32) -> Double { sqlite3_column_double(statement, i) }
        func isNull(_ i: Int32) -> Bool { sqlite3_column_type(statement, i) == SQLITE_NULL }
        func text(_ i: Int32) -> String? { sqlite3_column_text(statement, i).map { String(cString: $0) } }
    }

    func each(_ sql: String, _ body: (Row) throws -> Void) throws {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw NanoLibraryError.sqlite(String(cString: sqlite3_errmsg(handle)))
        }
        defer { sqlite3_finalize(statement) }
        while true {
            switch sqlite3_step(statement) {
            case SQLITE_ROW: try body(Row(statement: statement))
            case SQLITE_DONE: return
            default: throw NanoLibraryError.sqlite(String(cString: sqlite3_errmsg(handle)))
            }
        }
    }
}
