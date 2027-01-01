import Foundation

/// iPod shuffle 4th gen driver.
///
/// On-device files:
///  - `iPod_Control/iTunes/iTunesSD`    the database the firmware plays from (written here)
///  - `iPod_Control/iTunes/iTunesStats` per-track bookmark/play/skip counts, iTunesSD order (rewritten
///    in the new order on every write so bookmarks follow their track)
///  - `iPod_Control/iTunes/iTunesPState` playback state (current track index, volume); deleted when
///    tracks are removed because its index would point at the wrong track — the iPod recreates it
///  - `iPod_Control/iTunes/iTunesDB`    NOT written. The firmware doesn't read it (nims11/IPod-Shuffle-4g
///    and libs4g drive 4G shuffles with iTunesSD only); iVox reads it only for names of Apple-added tracks.
///  - `iPod_Control/iVox/Library.json`  iVox sidecar with titles/album/artist/playlist names, which
///    iTunesSD cannot hold.
///  - `iPod_Control/Speakable/{Tracks,Playlists}/<dbid hex>.wav` VoiceOver clips.
public final class ShuffleDriver: DeviceDriver {
    public let kind: DeviceKind = .shuffle4G
    public let mountURL: URL
    let speech: SpeechSynthesizer
    /// If set, `iPod_Control/iTunes` is backed up here before every database write.
    let backupDirectory: URL?
    /// VoiceOver flag written to iTunesSD. Needed to select playlists (books) on a shuffle.
    let enableVoiceOver: Bool

    public convenience init(mountURL: URL) throws {
        try self.init(mountURL: mountURL, speech: SaySpeechSynthesizer())
    }

    public init(mountURL: URL, speech: SpeechSynthesizer, backupDirectory: URL? = nil, enableVoiceOver: Bool = true) throws {
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: mountURL.appendingPathComponent("iPod_Control").path, isDirectory: &isDir),
              isDir.boolValue else { throw DeviceError.notAnIPod }
        self.mountURL = mountURL; self.speech = speech
        self.backupDirectory = backupDirectory; self.enableVoiceOver = enableVoiceOver
    }

    /// Volumes holding a shuffle 3G/4G database (iTunesSD starting with "bdhs").
    public static func detect(in volumes: [URL]) -> [URL] {
        volumes.filter { v in
            guard let h = try? FileHandle(forReadingFrom: v.appendingPathComponent("iPod_Control/iTunes/iTunesSD")) else { return false }
            defer { try? h.close() }
            return (try? h.read(upToCount: 4)) == Data("bdhs".utf8)
        }
    }

    // MARK: Paths

    var iTunesDir: URL { mountURL.appendingPathComponent("iPod_Control/iTunes") }
    var sdURL: URL { iTunesDir.appendingPathComponent("iTunesSD") }
    var statsURL: URL { iTunesDir.appendingPathComponent("iTunesStats") }
    var pstateURL: URL { iTunesDir.appendingPathComponent("iTunesPState") }
    var sidecarURL: URL { mountURL.appendingPathComponent("iPod_Control/iVox/Library.json") }
    var musicDir: URL { mountURL.appendingPathComponent("iPod_Control/Music") }

    func fileURL(forDevicePath p: String) -> URL {
        mountURL.appendingPathComponent(String(p.replacingOccurrences(of: ":", with: "/").drop { $0 == "/" }))
    }

    static func normalise(_ p: String) -> String {
        let s = p.replacingOccurrences(of: ":", with: "/")
        return s.hasPrefix("/") ? s : "/" + s
    }

    // MARK: DeviceDriver

    public func capacity() throws -> (total: Int64, free: Int64) {
        do {
            let v = try mountURL.resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityKey])
            return (Int64(v.volumeTotalCapacity ?? 0), Int64(v.volumeAvailableCapacity ?? 0))
        } catch {
            throw DeviceError.io("capacity: \(error.localizedDescription)")
        }
    }

    public func readTracks() throws -> [DeviceTrack] {
        let db = try loadDatabase()
        let sidecar = loadSidecar()
        let apple = loadAppleNames()
        return db.tracks.map { deviceTrack($0, sidecar: sidecar, apple: apple) }
    }

    public func readStats() throws -> [TrackStats] {
        let db = try loadDatabase()
        let stats = try ITunesStats.read(from: statsURL)
        return db.tracks.enumerated().map { i, t in
            let e = i < stats.count ? stats[i] : .empty
            return TrackStats(path: Self.normalise(t.path), playCount: e.playCount, skipCount: e.skipCount, bookmarkMs: e.bookmarkMs)
        }
    }

    public func backupDatabase(to directory: URL) throws -> URL {
        let fm = FileManager.default
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyyMMdd-HHmmss-SSS"
        let base = "iVox-backup-\(f.string(from: Date()))"
        var folder = directory.appendingPathComponent(base)
        var n = 1
        while fm.fileExists(atPath: folder.path) {
            n += 1; folder = directory.appendingPathComponent("\(base)-\(n)")
        }
        do {
            try fm.createDirectory(at: folder, withIntermediateDirectories: true)
            if fm.fileExists(atPath: iTunesDir.path) {
                try fm.copyItem(at: iTunesDir, to: folder.appendingPathComponent("iTunes"))
            }
            let sidecarDir = sidecarURL.deletingLastPathComponent()
            if fm.fileExists(atPath: sidecarDir.path) {
                try fm.copyItem(at: sidecarDir, to: folder.appendingPathComponent("iVox"))
            }
        } catch {
            throw DeviceError.io("backup failed: \(error.localizedDescription)")
        }
        return folder
    }

    public func addTracks(_ tracks: [TrackToAdd]) throws -> [DeviceTrack] {
        guard !tracks.isEmpty else { return [] }
        let fm = FileManager.default
        var db = try loadDatabase()
        var stats = try alignedStats(count: db.tracks.count)
        var sidecar = loadSidecar()
        let apple = loadAppleNames()

        // Space check before touching the device.
        var needed: Int64 = 0
        for t in tracks {
            if let p = t.devicePath {
                guard fileExists(devicePath: p) else { throw DeviceError.io("missing on iPod: \(p)") }
                continue
            }
            guard let size = (try? fm.attributesOfItem(atPath: t.source.path))?[.size] as? NSNumber else {
                throw DeviceError.io("source missing: \(t.source.path)")
            }
            needed += size.int64Value
        }
        if let free = try? capacity().free, free > 0, needed > free {
            throw DeviceError.insufficientSpace(needed: needed, free: free)
        }

        let dirs = try musicDirs()
        var nextNumber = try nextIVoxNumber()
        var usedIds = Set(db.tracks.map(\.dbid) + db.playlists.map(\.dbid))
        var albumIds = idMap(db.tracks, sidecar: sidecar, apple: apple, key: \.album, id: \.albumId)
        var artistIds = idMap(db.tracks, sidecar: sidecar, apple: apple, key: \.artist, id: \.artistId)

        var copied: [URL] = []   // audio + clips to roll back if the write fails
        var newIndices: [Int] = []
        do {
            for t in tracks {
                let ext: String, dir: String, name: String
                if let p = t.devicePath {
                    // Already on the iPod: register it where it is; never copy over it or roll it back.
                    let parts = Self.normalise(p).split(separator: "/").map(String.init)
                    guard parts.count >= 2 else { throw DeviceError.io("bad device path: \(p)") }
                    name = parts[parts.count - 1]; dir = parts[parts.count - 2]
                    ext = (name as NSString).pathExtension.lowercased()
                } else {
                    ext = t.source.pathExtension.isEmpty ? "m4a" : t.source.pathExtension.lowercased()
                    dir = dirs[(nextNumber - 1) % dirs.count]
                    name = String(format: "IVOX%04d.%@", nextNumber, ext)
                    nextNumber += 1
                    let dest = musicDir.appendingPathComponent(dir).appendingPathComponent(name)
                    try fm.copyItem(at: t.source, to: dest)
                    copied.append(dest)
                }

                let dbid = Self.newId(&usedIds)
                var r = ShuffleTrackRecord(
                    path: "/iPod_Control/Music/\(dir)/\(name)", durationMs: t.durationMs, trackNumber: t.trackNumber,
                    isAudiobook: t.isAudiobook, dontSkipOnShuffle: !t.isAudiobook, rememberPosition: t.isAudiobook,
                    dbid: dbid, title: t.title, album: t.album, artist: t.artist,
                    fileType: ShuffleFileType(pathExtension: ext))
                r.albumId = Self.lookupId(t.album, in: &albumIds)
                r.artistId = Self.lookupId(t.artist, in: &artistIds)
                db.tracks.append(r)
                stats.append(.empty)
                newIndices.append(db.tracks.count - 1)
                sidecar.tracks[Self.hex(dbid)] = .init(title: t.title, album: t.album, artist: t.artist)
                copied.append(Speakable.trackURL(mountURL, dbid: dbid))
                speak(t.title, to: Speakable.trackURL(mountURL, dbid: dbid))
            }

            // Audiobooks: one audiobook playlist per book (album), appended to if it already exists.
            for i in newIndices where db.tracks[i].isAudiobook {
                let book = db.tracks[i].album.isEmpty ? db.tracks[i].title : db.tracks[i].album
                if let p = db.playlists.firstIndex(where: { $0.kind == .audiobook && sidecar.playlists[Self.hex($0.dbid)] == book }) {
                    db.playlists[p].trackIndices.append(i)
                } else {
                    let id = Self.newId(&usedIds)
                    db.playlists.append(ShufflePlaylist(name: book, kind: .audiobook, trackIndices: [i], dbid: id))
                    sidecar.playlists[Self.hex(id)] = book
                    copied.append(Speakable.playlistURL(mountURL, dbid: id))
                    speak(book, to: Speakable.playlistURL(mountURL, dbid: id))
                }
            }
            try writeDatabase(&db, stats: stats, sidecar: sidecar)
        } catch {
            for u in copied { try? fm.removeItem(at: u) }
            if let e = error as? DeviceError { throw e }
            throw DeviceError.io(error.localizedDescription)
        }
        return newIndices.map { deviceTrack(db.tracks[$0], sidecar: sidecar, apple: apple) }
    }

    public func removeTracks(paths: [String]) throws {
        let fm = FileManager.default
        var db = try loadDatabase()
        let stats = try alignedStats(count: db.tracks.count)
        var sidecar = loadSidecar()
        let wanted = Set(paths.map { Self.normalise($0).lowercased() })
        let remove = Set(db.tracks.indices.filter { wanted.contains(Self.normalise(db.tracks[$0].path).lowercased()) })
        guard !remove.isEmpty else { return }

        var newIndex: [Int: Int] = [:]
        var keptTracks: [ShuffleTrackRecord] = []
        var keptStats: [ShuffleStatEntry] = []
        for (i, t) in db.tracks.enumerated() where !remove.contains(i) {
            newIndex[i] = keptTracks.count
            keptTracks.append(t); keptStats.append(stats[i])
        }
        var keptPlaylists: [ShufflePlaylist] = []
        var droppedPlaylists: [ShufflePlaylist] = []
        for var p in db.playlists {
            p.trackIndices = p.trackIndices.compactMap { newIndex[$0] }
            if p.trackIndices.isEmpty { droppedPlaylists.append(p) } else { keptPlaylists.append(p) }
        }
        let removedTracks = remove.sorted().map { db.tracks[$0] }
        db.tracks = keptTracks
        db.playlists = keptPlaylists
        for t in removedTracks { sidecar.tracks[Self.hex(t.dbid)] = nil }
        for p in droppedPlaylists { sidecar.playlists[Self.hex(p.dbid)] = nil }

        try writeDatabase(&db, stats: keptStats, sidecar: sidecar)
        // Database no longer references these; now remove files (missing files are fine).
        try? fm.removeItem(at: pstateURL)
        for t in removedTracks {
            try? fm.removeItem(at: fileURL(forDevicePath: t.path))
            try? fm.removeItem(at: Speakable.trackURL(mountURL, dbid: t.dbid))
        }
        for p in droppedPlaylists where p.dbid != 0 {
            try? fm.removeItem(at: Speakable.playlistURL(mountURL, dbid: p.dbid))
        }
    }

    public func fileExists(devicePath: String) -> Bool {
        FileManager.default.fileExists(atPath: fileURL(forDevicePath: devicePath).path)
    }

    /// iVox audio files (`IVOXnnnn.*`, plus their `._` companions) that the database doesn't list —
    /// left behind when an add was cut off (e.g. the app quit mid-copy). Other files are never included.
    public func orphanedFiles(keeping: Set<String> = []) throws -> [URL] {
        let fm = FileManager.default
        // Without a database there's nothing to compare against — never guess.
        guard fm.fileExists(atPath: sdURL.path) else { return [] }
        let listed = Set(try loadDatabase().tracks.map { Self.normalise($0.path).lowercased() })
            .union(keeping.map { Self.normalise($0).lowercased() })
        var orphans: [URL] = []
        for d in try musicDirs() {
            let dir = musicDir.appendingPathComponent(d)
            for f in (try? fm.contentsOfDirectory(atPath: dir.path)) ?? [] {
                let base = f.hasPrefix("._") ? String(f.dropFirst(2)) : f
                guard base.uppercased().hasPrefix("IVOX") else { continue }
                if !listed.contains("/ipod_control/music/\(d)/\(base)".lowercased()) {
                    orphans.append(dir.appendingPathComponent(f))
                }
            }
        }
        return orphans
    }

    /// Deletes `orphanedFiles()`; returns the bytes freed.
    @discardableResult
    public func removeOrphanedFiles(keeping: Set<String> = []) throws -> Int64 {
        let fm = FileManager.default
        var freed: Int64 = 0
        for u in try orphanedFiles(keeping: keeping) {
            let size = ((try? fm.attributesOfItem(atPath: u.path))?[.size] as? NSNumber)?.int64Value ?? 0
            if (try? fm.removeItem(at: u)) != nil { freed += size }
        }
        return freed
    }

    public func writeBookmarks(_ bookmarks: [String: UInt32]) throws {
        var db = try loadDatabase()
        var stats = try alignedStats(count: db.tracks.count)
        let byPath = Dictionary(bookmarks.map { (Self.normalise($0.key).lowercased(), $0.value) }, uniquingKeysWith: { a, _ in a })
        var changed = false
        for i in db.tracks.indices {
            guard let ms = byPath[Self.normalise(db.tracks[i].path).lowercased()] else { continue }
            stats[i].bookmarkMs = ms
            db.tracks[i].bookmarkMs = ms
            changed = true
        }
        guard changed else { return }
        try writeDatabase(&db, stats: stats, sidecar: loadSidecar())
    }

    // MARK: Database IO

    func loadDatabase() throws -> ShuffleDatabase {
        guard FileManager.default.fileExists(atPath: sdURL.path) else {
            var db = ShuffleDatabase()
            db.header.voiceOverEnabled = enableVoiceOver
            return db
        }
        let data: Data
        do { data = try Data(contentsOf: sdURL) } catch { throw DeviceError.io("reading iTunesSD: \(error.localizedDescription)") }
        return try ITunesSD.decode(data)
    }

    /// Stats entries padded/truncated to the track count (the iPod may not have written all yet).
    func alignedStats(count: Int) throws -> [ShuffleStatEntry] {
        var s = try ITunesStats.read(from: statsURL)
        if s.count > count { s.removeLast(s.count - count) }
        while s.count < count { s.append(.empty) }
        return s
    }

    /// Normalises and writes iTunesSD, iTunesStats and the sidecar, then verifies iTunesSD.
    func writeDatabase(_ db: inout ShuffleDatabase, stats: [ShuffleStatEntry], sidecar: Sidecar) throws {
        // We write libgpod's / nims11's short hphs layout, so everything must match it (hardware regression
        // 2026-12-31: Apple's version 0x02010001 + short hphs + no master froze the shuffle):
        //  - header version 0x02000003 (Apple's 0x02010001 implies its 0x48-byte hphs),
        //  - a master playlist first, listing every track (audiobooks are still skipped by shuffle play
        //    via their dontSkipOnShuffle = false flag).
        db.playlists.removeAll { $0.kind == .master }
        db.playlists.removeAll { $0.trackIndices.isEmpty }
        db.playlists.insert(ShufflePlaylist(name: "", kind: .master, trackIndices: Array(db.tracks.indices)), at: 0)
        db.header.version = 0x0200_0003
        db.header.playlistHeaderExtra = Data()
        db.header.trackHeaderExtra = Data()
        db.header.extra = Data()
        if enableVoiceOver { db.header.voiceOverEnabled = true }

        let sd = try ITunesSD.encode(db)
        let st = ITunesStats.encode(stats)
        let side: Data
        do { side = try JSONEncoder.ivoxSorted.encode(sidecar) } catch { throw DeviceError.io("encoding sidecar: \(error)") }

        if let backupDirectory { _ = try backupDatabase(to: backupDirectory) }
        do {
            try FileManager.default.createDirectory(at: iTunesDir, withIntermediateDirectories: true)
            try FileManager.default.createDirectory(at: sidecarURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try sd.write(to: sdURL, options: .atomic)
            try st.write(to: statsURL, options: .atomic)
            try side.write(to: sidecarURL, options: .atomic)
        } catch {
            throw DeviceError.io("writing database: \(error.localizedDescription)")
        }
        guard (try? Data(contentsOf: sdURL)) == sd else {
            throw DeviceError.io("iTunesSD verification failed after write")
        }
    }

    // MARK: Metadata

    struct Sidecar: Codable, Equatable {
        struct Names: Codable, Equatable { var title: String; var album: String; var artist: String }
        var version = 1
        var tracks: [String: Names] = [:]      // key: dbid hex
        var playlists: [String: String] = [:]  // key: dbid hex → name
    }

    func loadSidecar() -> Sidecar {
        guard let d = try? Data(contentsOf: sidecarURL), let s = try? JSONDecoder().decode(Sidecar.self, from: d) else { return Sidecar() }
        return s
    }

    func loadAppleNames() -> [UInt64: ITunesDBMetadata.Names] {
        guard let d = try? Data(contentsOf: iTunesDir.appendingPathComponent("iTunesDB")) else { return [:] }
        return ITunesDBMetadata.read(d)
    }

    func deviceTrack(_ r: ShuffleTrackRecord, sidecar: Sidecar, apple: [UInt64: ITunesDBMetadata.Names]) -> DeviceTrack {
        let names = names(r, sidecar: sidecar, apple: apple)
        return DeviceTrack(path: Self.normalise(r.path), title: names.title, album: names.album, artist: names.artist,
                           trackNumber: r.trackNumber, durationMs: r.durationMs, isAudiobook: r.isAudiobook)
    }

    func names(_ r: ShuffleTrackRecord, sidecar: Sidecar, apple: [UInt64: ITunesDBMetadata.Names]) -> Sidecar.Names {
        if let s = sidecar.tracks[Self.hex(r.dbid)] { return s }
        if let a = apple[r.dbid], !a.title.isEmpty { return .init(title: a.title, album: a.album, artist: a.artist) }
        let stem = (Self.normalise(r.path) as NSString).lastPathComponent
        return .init(title: (stem as NSString).deletingPathExtension, album: "", artist: "")
    }

    func idMap(_ tracks: [ShuffleTrackRecord], sidecar: Sidecar, apple: [UInt64: ITunesDBMetadata.Names],
               key: KeyPath<Sidecar.Names, String>, id: KeyPath<ShuffleTrackRecord, UInt32>) -> [String: UInt32] {
        var m: [String: UInt32] = [:]
        for t in tracks { m[names(t, sidecar: sidecar, apple: apple)[keyPath: key]] = t[keyPath: id] }
        return m
    }

    static func lookupId(_ name: String, in map: inout [String: UInt32]) -> UInt32 {
        if let id = map[name] { return id }
        let id = (map.values.max() ?? 0) + 1
        map[name] = id
        return id
    }

    // MARK: Helpers

    static func hex(_ v: UInt64) -> String { String((Speakable.fileName(for: v)).dropLast(4)).lowercased() }

    static func newId(_ used: inout Set<UInt64>) -> UInt64 {
        while true {
            let v = UInt64.random(in: 1...UInt64.max)
            if used.insert(v).inserted { return v }
        }
    }

    /// Existing `Fxx` music folders, sorted; creates F00 if there are none.
    func musicDirs() throws -> [String] {
        let fm = FileManager.default
        let names = ((try? fm.contentsOfDirectory(atPath: musicDir.path)) ?? [])
            .filter { $0.count == 3 && $0.uppercased().hasPrefix("F") && Int($0.dropFirst()) != nil }
            .sorted()
        if !names.isEmpty { return names }
        do { try fm.createDirectory(at: musicDir.appendingPathComponent("F00"), withIntermediateDirectories: true) }
        catch { throw DeviceError.io("creating music folder: \(error.localizedDescription)") }
        return ["F00"]
    }

    /// 1 + the highest IVOXnnnn number found in any music folder.
    func nextIVoxNumber() throws -> Int {
        let fm = FileManager.default
        var maxN = 0
        for d in try musicDirs() {
            for f in (try? fm.contentsOfDirectory(atPath: musicDir.appendingPathComponent(d).path)) ?? [] {
                let stem = (f as NSString).deletingPathExtension.uppercased()
                if stem.hasPrefix("IVOX"), let n = Int(stem.dropFirst(4)) { maxN = max(maxN, n) }
            }
        }
        return maxN + 1
    }

    /// VoiceOver is best-effort: a failed clip must not fail a sync (the iPod just stays silent for it).
    func speak(_ text: String, to url: URL) {
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? speech.synthesize(text, to: url)
    }
}

extension JSONEncoder {
    static var ivoxSorted: JSONEncoder {
        let e = JSONEncoder()
        e.outputFormatting = [.sortedKeys, .prettyPrinted]
        return e
    }
}
