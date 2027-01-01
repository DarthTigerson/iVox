import Foundation

// iTunesSD codec for iPod shuffle 3rd/4th generation ("shadow DB v2").
//
// Sources:
//  - libgpod src/itdb_itunesdb.c: write_bdhs / write_hths / write_rths / write_hphs / write_lphs
//    (https://github.com/gtkpod/libgpod/blob/master/src/itdb_itunesdb.c)
//  - nims11/IPod-Shuffle-4g ipod-shuffle-4g.py (field names, 4G-tested writer)
//  - codeberg.org/hew02/libs4g s4g.h / s4g.c (hphs "0xffff when none" rule)
//  - Confirmed byte-for-byte against a real 4G database written by Apple Music/Finder
//    (Tests/IVoxCoreTests/Fixtures/shuffle4g-real/iTunesSD).
//
// Everything is little-endian. Layout:
//
// bdhs (main header, 0x40 bytes)
//   0x00 "bdhs"   0x04 u32 version (libgpod 0x02000003; Apple Music writes 0x02010001)
//   0x08 u32 header length (0x40)   0x0C u32 track count   0x10 u32 playlist count (non-empty)
//   0x14 8 bytes unknown            0x1C u8 max volume     0x1D u8 VoiceOver enabled
//   0x1E u16 unknown                0x20 u32 tracks excluding audiobooks/podcasts
//   0x24 u32 offset of hths         0x28 u32 offset of hphs   0x2C 20 bytes unknown
// hths (track list header): "hths", u32 length (0x14 + 4n), u32 n, 8 bytes unknown, n x u32 rths offsets
// rths (track, 0x174 bytes + 4 per chapter):
//   0x000 "rths" 0x004 u32 length  0x008 u32 start ms  0x00C u32 stop ms (Apple writes the duration)
//   0x010 i32 volume gain  0x014 u32 file type (1 MP3, 2 AAC, 4 WAV)  0x018 256 bytes UTF-8 path, NUL padded
//   0x118 u32 bookmark ms  0x11C u8 "don't skip" (1 = included in shuffle; 0 for audiobooks)
//   0x11D u8 remember playback position  0x11E u8 gapless album  0x11F u8 unknown
//   0x120 u32 pregap  0x124 u32 postgap  0x128 u32 sample count  0x12C u32 unknown
//   0x130 u32 gapless data  0x134 u32 unknown  0x138 u32 album id  0x13C u16 track no  0x13E u16 disc no
//   0x140 u32 unknown  0x144 u32 chapter count (*)  0x148 u64 dbid (also Speakable/Tracks file name)
//   0x150 u32 artist id  0x154 32 bytes unknown  0x174 chapter count x u32 chapter start ms (*)
//   (*) not in libgpod (which writes zeros / fixed 0x174); observed in the Apple-written file:
//       a 27-chapter m4b has 0x1B at 0x144 and 27 ascending ms offsets starting at 0 from 0x174.
// hphs (playlist list header): "hphs", u32 length (0x14 + 4n), u16 n, u16 unknown,
//   u16 non-podcast playlists (0xFFFF if no podcast playlists), u16 master playlists (0xFFFF if none),
//   u16 non-audiobook playlists (0xFFFF if no audiobook playlists), u16 unknown, n x u32 lphs offsets.
//   Apple Music writes 48 more (unknown) bytes before the offsets; kept verbatim in `playlistHeaderExtra`.
// lphs (playlist): "lphs", u32 length (0x2C + 4n), u32 n, u32 non-audiobook/podcast members,
//   u64 dbid (Speakable/Playlists file name; 0 for master = built-in "All songs"),
//   u32 type (1 master, 2 normal, 3 podcast, 4 audiobook), 16 bytes unknown, n x u32 track index.

public struct ShuffleHeader: Sendable, Equatable {
    public var version: UInt32 = 0x0200_0003
    public var maxVolume: UInt8 = 0
    public var voiceOverEnabled: Bool = true
    public var reserved14 = Data(count: 8)
    public var reserved1E: UInt16 = 0
    public var reserved2C = Data(count: 20)
    /// Bytes after 0x40 if a future header is longer.
    public var extra = Data()
    public var trackHeaderReserved = Data(count: 8)
    public var trackHeaderExtra = Data()
    public var playlistHeaderReserved0A: UInt16 = 0
    public var playlistHeaderReserved12: UInt16 = 0
    /// Unknown bytes Apple Music writes between the hphs counts and the offsets table.
    public var playlistHeaderExtra = Data()

    public init() {}
}

public struct ShuffleDatabase: Sendable, Equatable {
    public var tracks: [ShuffleTrackRecord]
    public var playlists: [ShufflePlaylist]
    public var header: ShuffleHeader

    public init(tracks: [ShuffleTrackRecord] = [], playlists: [ShufflePlaylist] = [], header: ShuffleHeader = ShuffleHeader()) {
        self.tracks = tracks; self.playlists = playlists; self.header = header
    }
}

public enum ShuffleFileType: Sendable, Equatable {
    case mp3, aac, wav
    case other(UInt32)

    public init(raw: UInt32) {
        switch raw {
        case 1: self = .mp3
        case 2: self = .aac
        case 4: self = .wav
        default: self = .other(raw)
        }
    }

    public var raw: UInt32 {
        switch self {
        case .mp3: 1
        case .aac: 2
        case .wav: 4
        case .other(let v): v
        }
    }

    public init(pathExtension ext: String) {
        switch ext.lowercased() {
        case "mp3": self = .mp3
        case "wav": self = .wav
        default: self = .aac   // m4a, m4b, aac, m4p
        }
    }
}

public struct ShuffleTrackRecord: Sendable, Equatable {
    public var path: String
    /// Stored in the "stop at" field, as Apple Music does.
    public var durationMs: UInt32
    public var trackNumber: Int
    /// Not a byte in iTunesSD: derived on decode from audiobook-playlist membership or
    /// (rememberPosition && !dontSkipOnShuffle). Feeds the "non-audiobook" counts on encode.
    public var isAudiobook: Bool
    public var dontSkipOnShuffle: Bool
    public var rememberPosition: Bool
    public var dbid: UInt64
    /// Not stored in iTunesSD (decoded as ""). The driver fills these from its sidecar / iTunesDB.
    public var title: String
    public var album: String
    public var artist: String

    public var fileType: ShuffleFileType
    public var startMs: UInt32 = 0
    public var volume: Int32 = 0
    public var bookmarkMs: UInt32 = 0
    public var gaplessAlbum: UInt8 = 0
    public var unknown11F: UInt8 = 0
    public var pregap: UInt32 = 0
    public var postgap: UInt32 = 0
    public var sampleCount: UInt32 = 0
    public var unknown12C: UInt32 = 0
    public var gaplessData: UInt32 = 0
    public var unknown134: UInt32 = 0
    public var albumId: UInt32 = 0
    public var discNumber: UInt16 = 0
    public var unknown140: UInt32 = 0
    public var artistId: UInt32 = 0
    public var reserved154 = Data(count: 32)
    public var chapterStartsMs: [UInt32] = []
    /// Bytes after the chapter table, if any.
    public var trailing = Data()

    public init(path: String, durationMs: UInt32, trackNumber: Int, isAudiobook: Bool,
                dontSkipOnShuffle: Bool, rememberPosition: Bool, dbid: UInt64,
                title: String = "", album: String = "", artist: String = "",
                fileType: ShuffleFileType = .aac) {
        self.path = path; self.durationMs = durationMs; self.trackNumber = trackNumber
        self.isAudiobook = isAudiobook; self.dontSkipOnShuffle = dontSkipOnShuffle
        self.rememberPosition = rememberPosition; self.dbid = dbid
        self.title = title; self.album = album; self.artist = artist; self.fileType = fileType
    }
}

public struct ShufflePlaylist: Sendable, Equatable {
    public enum Kind: Sendable, Equatable {
        case master, normal, audiobook, podcast
        case other(UInt32)

        init(raw: UInt32) {
            switch raw {
            case 1: self = .master
            case 2: self = .normal
            case 3: self = .podcast
            case 4: self = .audiobook
            default: self = .other(raw)
            }
        }

        var raw: UInt32 {
            switch self {
            case .master: 1
            case .normal: 2
            case .podcast: 3
            case .audiobook: 4
            case .other(let v): v
            }
        }
    }

    /// Not stored in iTunesSD (decoded as ""); the driver keeps names in its sidecar.
    public var name: String
    public var kind: Kind
    public var trackIndices: [Int]
    /// Speakable/Playlists file name. 0 for the master playlist (built-in "All songs").
    public var dbid: UInt64
    public var reserved = Data(count: 16)

    public init(name: String, kind: Kind, trackIndices: [Int], dbid: UInt64 = 0) {
        self.name = name; self.kind = kind; self.trackIndices = trackIndices; self.dbid = dbid
    }
}

public enum ITunesSD {
    static let headerLength = 0x40
    static let trackFixedLength = 0x174
    static let pathLength = 256
    static let playlistFixedLength = 0x2C

    // MARK: Encode

    public static func encode(_ db: ShuffleDatabase) throws -> Data {
        let h = db.header
        let nonStandard = nonStandardTracks(db)
        var w = LEWriter()

        // bdhs
        w.tag("bdhs")
        w.u32(h.version)
        w.u32(UInt32(headerLength + h.extra.count))
        w.u32(UInt32(db.tracks.count))
        w.u32(UInt32(db.playlists.count))
        w.bytes(fixedLength(h.reserved14, 8))
        w.u8(h.maxVolume)
        w.u8(h.voiceOverEnabled ? 1 : 0)
        w.u16(h.reserved1E)
        w.u32(UInt32(db.tracks.count - nonStandard.count))
        let trackHeaderOffsetField = w.position; w.u32(0)
        let playlistHeaderOffsetField = w.position; w.u32(0)
        w.bytes(fixedLength(h.reserved2C, 20))
        w.bytes(h.extra)

        // hths
        w.patch32(UInt32(w.position), at: trackHeaderOffsetField)
        w.tag("hths")
        w.u32(UInt32(0x14 + h.trackHeaderExtra.count + 4 * db.tracks.count))
        w.u32(UInt32(db.tracks.count))
        w.bytes(fixedLength(h.trackHeaderReserved, 8))
        w.bytes(h.trackHeaderExtra)
        var trackOffsetField = w.position
        w.zeros(4 * db.tracks.count)
        for t in db.tracks {
            w.patch32(UInt32(w.position), at: trackOffsetField)
            trackOffsetField += 4
            try writeTrack(t, into: &w)
        }

        // hphs
        let podcasts = db.playlists.filter { $0.kind == .podcast }.count
        let masters = db.playlists.filter { $0.kind == .master }.count
        let audiobooks = db.playlists.filter { $0.kind == .audiobook }.count
        let n = db.playlists.count
        w.patch32(UInt32(w.position), at: playlistHeaderOffsetField)
        w.tag("hphs")
        w.u32(UInt32(0x14 + h.playlistHeaderExtra.count + 4 * n))
        w.u16(UInt16(n))
        w.u16(h.playlistHeaderReserved0A)
        w.u16(podcasts == 0 ? 0xFFFF : UInt16(n - podcasts))
        w.u16(masters == 0 ? 0xFFFF : UInt16(masters))
        w.u16(audiobooks == 0 ? 0xFFFF : UInt16(n - audiobooks))
        w.u16(h.playlistHeaderReserved12)
        w.bytes(h.playlistHeaderExtra)
        var playlistOffsetField = w.position
        w.zeros(4 * n)
        for p in db.playlists {
            w.patch32(UInt32(w.position), at: playlistOffsetField)
            playlistOffsetField += 4
            for i in p.trackIndices where !db.tracks.indices.contains(i) {
                throw DeviceError.corruptDatabase("playlist references track \(i) of \(db.tracks.count)")
            }
            w.tag("lphs")
            w.u32(UInt32(playlistFixedLength + 4 * p.trackIndices.count))
            w.u32(UInt32(p.trackIndices.count))
            w.u32(UInt32(p.trackIndices.filter { !nonStandard.contains($0) }.count))
            w.u64(p.kind == .master ? 0 : p.dbid)
            w.u32(p.kind.raw)
            w.bytes(fixedLength(p.reserved, 16))
            for i in p.trackIndices { w.u32(UInt32(i)) }
        }
        return w.data
    }

    private static func writeTrack(_ t: ShuffleTrackRecord, into w: inout LEWriter) throws {
        let pathBytes = Data(t.path.replacingOccurrences(of: ":", with: "/").utf8)
        guard pathBytes.count <= pathLength else {
            throw DeviceError.io("iTunesSD path longer than \(pathLength) bytes: \(t.path)")
        }
        let start = w.position
        w.tag("rths")
        w.u32(UInt32(trackFixedLength + 4 * t.chapterStartsMs.count + t.trailing.count))
        w.u32(t.startMs)
        w.u32(t.durationMs)
        w.u32(UInt32(bitPattern: t.volume))
        w.u32(t.fileType.raw)
        w.bytes(pathBytes)
        w.zeros(pathLength - pathBytes.count)
        w.u32(t.bookmarkMs)
        w.u8(t.dontSkipOnShuffle ? 1 : 0)
        w.u8(t.rememberPosition ? 1 : 0)
        w.u8(t.gaplessAlbum)
        w.u8(t.unknown11F)
        w.u32(t.pregap)
        w.u32(t.postgap)
        w.u32(t.sampleCount)
        w.u32(t.unknown12C)
        w.u32(t.gaplessData)
        w.u32(t.unknown134)
        w.u32(t.albumId)
        w.u16(UInt16(clamping: t.trackNumber))
        w.u16(t.discNumber)
        w.u32(t.unknown140)
        w.u32(UInt32(t.chapterStartsMs.count))
        w.u64(t.dbid)
        w.u32(t.artistId)
        w.bytes(fixedLength(t.reserved154, 32))
        assert(w.position - start == trackFixedLength)
        for c in t.chapterStartsMs { w.u32(c) }
        w.bytes(t.trailing)
    }

    /// Indices of tracks that are audiobooks or podcasts (excluded from the "standard" counts).
    private static func nonStandardTracks(_ db: ShuffleDatabase) -> Set<Int> {
        var s = Set(db.tracks.indices.filter { db.tracks[$0].isAudiobook })
        for p in db.playlists where p.kind == .podcast { s.formUnion(p.trackIndices) }
        return s
    }

    // MARK: Decode

    public static func decode(_ data: Data) throws -> ShuffleDatabase {
        let r = LEReader(data, what: "iTunesSD")
        guard r.count >= headerLength else { throw DeviceError.corruptDatabase("iTunesSD too short (\(r.count) bytes)") }
        guard try r.tag(0) == "bdhs" else { throw DeviceError.corruptDatabase("not an iTunesSD (bad magic)") }

        var h = ShuffleHeader()
        h.version = try r.u32(0x04)
        let headerLen = Int(try r.u32(0x08))
        guard headerLen >= headerLength else { throw DeviceError.corruptDatabase("bdhs header length \(headerLen)") }
        let trackCount = Int(try r.u32(0x0C))
        let playlistCount = Int(try r.u32(0x10))
        h.reserved14 = try r.bytes(0x14, 8)
        h.maxVolume = try r.u8(0x1C)
        h.voiceOverEnabled = try r.u8(0x1D) != 0
        h.reserved1E = try r.u16(0x1E)
        let hthsOffset = Int(try r.u32(0x24))
        let hphsOffset = Int(try r.u32(0x28))
        h.reserved2C = try r.bytes(0x2C, 20)
        h.extra = try r.bytes(headerLength, headerLen - headerLength)

        // hths — Finder omits it entirely (offset 0) when the database has no tracks.
        var tracks: [ShuffleTrackRecord] = []
        let n: Int
        if trackCount == 0 && hthsOffset == 0 {
            n = 0
        } else {
            guard try r.tag(hthsOffset) == "hths" else { throw DeviceError.corruptDatabase("missing hths at \(hthsOffset)") }
            let hthsLen = Int(try r.u32(hthsOffset + 4))
            n = Int(try r.u32(hthsOffset + 8))
            guard n == trackCount, hthsLen >= 0x14 + 4 * n else {
                throw DeviceError.corruptDatabase("hths count/length mismatch")
            }
            h.trackHeaderReserved = try r.bytes(hthsOffset + 12, 8)
            let trackTable = hthsOffset + hthsLen - 4 * n
            h.trackHeaderExtra = try r.bytes(hthsOffset + 0x14, trackTable - (hthsOffset + 0x14))
            tracks.reserveCapacity(n)
            for i in 0..<n {
                tracks.append(try readTrack(r, at: Int(try r.u32(trackTable + 4 * i))))
            }
        }

        // hphs
        guard try r.tag(hphsOffset) == "hphs" else { throw DeviceError.corruptDatabase("missing hphs at \(hphsOffset)") }
        let hphsLen = Int(try r.u32(hphsOffset + 4))
        let pn = Int(try r.u16(hphsOffset + 8))
        guard pn == playlistCount, hphsLen >= 0x14 + 4 * pn else {
            throw DeviceError.corruptDatabase("hphs count/length mismatch")
        }
        h.playlistHeaderReserved0A = try r.u16(hphsOffset + 0x0A)
        h.playlistHeaderReserved12 = try r.u16(hphsOffset + 0x12)
        let playlistTable = hphsOffset + hphsLen - 4 * pn
        h.playlistHeaderExtra = try r.bytes(hphsOffset + 0x14, playlistTable - (hphsOffset + 0x14))
        var playlists: [ShufflePlaylist] = []
        for i in 0..<pn {
            let o = Int(try r.u32(playlistTable + 4 * i))
            guard try r.tag(o) == "lphs" else { throw DeviceError.corruptDatabase("missing lphs at \(o)") }
            let count = Int(try r.u32(o + 8))
            guard Int(try r.u32(o + 4)) >= playlistFixedLength + 4 * count else {
                throw DeviceError.corruptDatabase("lphs length mismatch at \(o)")
            }
            var p = ShufflePlaylist(name: "", kind: .init(raw: try r.u32(o + 0x18)), trackIndices: [], dbid: try r.u64(o + 0x10))
            p.reserved = try r.bytes(o + 0x1C, 16)
            for j in 0..<count {
                let idx = Int(try r.u32(o + playlistFixedLength + 4 * j))
                guard idx < n else { throw DeviceError.corruptDatabase("playlist track index \(idx) out of range") }
                p.trackIndices.append(idx)
            }
            playlists.append(p)
        }
        for p in playlists where p.kind == .audiobook {
            for i in p.trackIndices { tracks[i].isAudiobook = true }
        }
        return ShuffleDatabase(tracks: tracks, playlists: playlists, header: h)
    }

    private static func readTrack(_ r: LEReader, at o: Int) throws -> ShuffleTrackRecord {
        guard try r.tag(o) == "rths" else { throw DeviceError.corruptDatabase("missing rths at \(o)") }
        let len = Int(try r.u32(o + 4))
        guard len >= trackFixedLength else { throw DeviceError.corruptDatabase("rths length \(len) at \(o)") }
        try r.check(o, len)
        let rawPath = try r.bytes(o + 0x18, pathLength)
        let pathBytes = rawPath.prefix { $0 != 0 }
        guard let path = String(data: pathBytes, encoding: .utf8) else {
            throw DeviceError.corruptDatabase("track path is not UTF-8 at \(o)")
        }
        let dontSkip = try r.u8(o + 0x11C) != 0
        let remember = try r.u8(o + 0x11D) != 0
        var t = ShuffleTrackRecord(path: path, durationMs: try r.u32(o + 0x0C),
                                   trackNumber: Int(try r.u16(o + 0x13C)),
                                   isAudiobook: remember && !dontSkip,
                                   dontSkipOnShuffle: dontSkip, rememberPosition: remember,
                                   dbid: try r.u64(o + 0x148),
                                   fileType: ShuffleFileType(raw: try r.u32(o + 0x14)))
        t.startMs = try r.u32(o + 0x08)
        t.volume = Int32(bitPattern: try r.u32(o + 0x10))
        t.bookmarkMs = try r.u32(o + 0x118)
        t.gaplessAlbum = try r.u8(o + 0x11E)
        t.unknown11F = try r.u8(o + 0x11F)
        t.pregap = try r.u32(o + 0x120)
        t.postgap = try r.u32(o + 0x124)
        t.sampleCount = try r.u32(o + 0x128)
        t.unknown12C = try r.u32(o + 0x12C)
        t.gaplessData = try r.u32(o + 0x130)
        t.unknown134 = try r.u32(o + 0x134)
        t.albumId = try r.u32(o + 0x138)
        t.discNumber = try r.u16(o + 0x13E)
        t.unknown140 = try r.u32(o + 0x140)
        let chapters = Int(try r.u32(o + 0x144))
        t.artistId = try r.u32(o + 0x150)
        t.reserved154 = try r.bytes(o + 0x154, 32)
        guard trackFixedLength + 4 * chapters <= len else {
            throw DeviceError.corruptDatabase("rths chapter table overflows record at \(o)")
        }
        t.chapterStartsMs = try (0..<chapters).map { try r.u32(o + trackFixedLength + 4 * $0) }
        let used = trackFixedLength + 4 * chapters
        t.trailing = try r.bytes(o + used, len - used)
        return t
    }
}
