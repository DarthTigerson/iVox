import Foundation

// iTunesStats codec, shuffle 3G/4G ("new" format). Written by the iPod; one entry per
// iTunesSD track, in iTunesSD track order.
//
// Source: libgpod src/itdb_itunesdb.c, itunesstats_read() (non-shuffle-2G branch):
//   0x00 u32 entry count, 0x04 u32 unknown (0), then entries starting at 0x08:
//   +0x00 u32 entry length (>= 0x20)  +0x04 u32 bookmark ms  +0x08 u32 play count
//   +0x0C u32 "time_played" (last played, Mac time)  +0x10 u32 skip count
//   +0x14 u32 last skipped (Mac time)  +0x18 8 bytes unknown (zeros so far)
// Note: libgpod's loop never advances `seek` (a bug); entries are contiguous, advanced by length.
// Confirmed against the real 4G fixture: count 1, one 0x20 entry, bookmark 0x820C (33 292 ms).

public struct ShuffleStatEntry: Sendable, Equatable {
    public var bookmarkMs: UInt32
    public var playCount: UInt32
    public var skipCount: UInt32
    public var lastPlayed: UInt32
    public var lastSkipped: UInt32
    /// The 8 unknown bytes plus anything beyond 0x20 in a longer entry.
    public var reserved: Data

    public init(bookmarkMs: UInt32, playCount: UInt32, skipCount: UInt32, lastPlayed: UInt32,
                lastSkipped: UInt32 = 0, reserved: Data = Data(count: 8)) {
        self.bookmarkMs = bookmarkMs; self.playCount = playCount; self.skipCount = skipCount
        self.lastPlayed = lastPlayed; self.lastSkipped = lastSkipped; self.reserved = reserved
    }

    public static let empty = ShuffleStatEntry(bookmarkMs: 0, playCount: 0, skipCount: 0, lastPlayed: 0)
}

public enum ITunesStats {
    static let entryLength = 0x20

    public static func decode(_ data: Data) throws -> [ShuffleStatEntry] {
        if data.isEmpty { return [] }
        let r = LEReader(data, what: "iTunesStats")
        let count = Int(try r.u32(0))
        var entries: [ShuffleStatEntry] = []
        var o = 8
        for _ in 0..<count {
            let len = Int(try r.u32(o))
            guard len >= entryLength else {
                throw DeviceError.corruptDatabase("iTunesStats entry length \(len) < \(entryLength)")
            }
            try r.check(o, len)
            entries.append(ShuffleStatEntry(
                bookmarkMs: try r.u32(o + 0x04), playCount: try r.u32(o + 0x08),
                skipCount: try r.u32(o + 0x10), lastPlayed: try r.u32(o + 0x0C),
                lastSkipped: try r.u32(o + 0x14), reserved: try r.bytes(o + 0x18, len - 0x18)))
            o += len
        }
        return entries
    }

    /// Reads the file; a missing or zero-length file means "no stats yet".
    public static func read(from url: URL) throws -> [ShuffleStatEntry] {
        guard FileManager.default.fileExists(atPath: url.path) else { return [] }
        do { return try decode(try Data(contentsOf: url)) }
        catch let e as DeviceError { throw e }
        catch { throw DeviceError.io("reading \(url.lastPathComponent): \(error.localizedDescription)") }
    }

    public static func encode(_ entries: [ShuffleStatEntry]) -> Data {
        var w = LEWriter()
        w.u32(UInt32(entries.count))
        w.u32(0)
        for e in entries {
            let reserved = e.reserved.count >= 8 ? e.reserved : fixedLength(e.reserved, 8)
            w.u32(UInt32(0x18 + reserved.count))
            w.u32(e.bookmarkMs)
            w.u32(e.playCount)
            w.u32(e.lastPlayed)
            w.u32(e.skipCount)
            w.u32(e.lastSkipped)
            w.bytes(reserved)
        }
        return w.data
    }
}
