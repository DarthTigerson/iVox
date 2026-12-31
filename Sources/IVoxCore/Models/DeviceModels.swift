import Foundation

public enum DeviceKind: String, Codable, Sendable {
    case shuffle4G
    case nano7G
}

/// A track as stored on the iPod. `path` is iPod-relative with ":" or "/" normalised to "/",
/// e.g. "/iPod_Control/Music/F03/IVOX0001.m4a". It is the stable key for a track.
public struct DeviceTrack: Codable, Sendable, Equatable {
    public var path: String
    public var title: String
    public var album: String
    public var artist: String
    public var trackNumber: Int
    public var durationMs: UInt32
    public var isAudiobook: Bool

    public init(path: String, title: String, album: String, artist: String,
                trackNumber: Int, durationMs: UInt32, isAudiobook: Bool) {
        self.path = path; self.title = title; self.album = album; self.artist = artist
        self.trackNumber = trackNumber; self.durationMs = durationMs; self.isAudiobook = isAudiobook
    }
}

/// Per-track stats the iPod recorded.
public struct TrackStats: Codable, Sendable, Equatable {
    public var path: String
    public var playCount: UInt32
    public var skipCount: UInt32
    public var bookmarkMs: UInt32

    public init(path: String, playCount: UInt32, skipCount: UInt32, bookmarkMs: UInt32) {
        self.path = path; self.playCount = playCount; self.skipCount = skipCount; self.bookmarkMs = bookmarkMs
    }
}

/// A file to copy onto the device plus the metadata to write for it.
public struct TrackToAdd: Sendable, Equatable {
    public var source: URL
    public var title: String
    public var album: String
    public var artist: String
    public var trackNumber: Int
    public var durationMs: UInt32
    public var isAudiobook: Bool

    public init(source: URL, title: String, album: String, artist: String,
                trackNumber: Int, durationMs: UInt32, isAudiobook: Bool) {
        self.source = source; self.title = title; self.album = album; self.artist = artist
        self.trackNumber = trackNumber; self.durationMs = durationMs; self.isAudiobook = isAudiobook
    }
}

public enum DeviceError: Error, Equatable {
    case notAnIPod
    case unsupportedDatabase(String)
    case corruptDatabase(String)
    case insufficientSpace(needed: Int64, free: Int64)
    case io(String)
}

/// Everything iVox needs from an iPod. Phase 1: ShuffleDriver. Phase 2: NanoDriver.
public protocol DeviceDriver: Sendable {
    var kind: DeviceKind { get }
    var mountURL: URL { get }

    /// Total and free bytes on the device volume.
    func capacity() throws -> (total: Int64, free: Int64)
    /// Tracks currently in the device database, in database order.
    func readTracks() throws -> [DeviceTrack]
    /// Stats for every track in the database (keyed by `path`).
    func readStats() throws -> [TrackStats]
    /// Copies the backup of iPod_Control/iTunes to `directory`; returns the backup folder.
    func backupDatabase(to directory: URL) throws -> URL
    /// Copies files, appends them to the database, writes it; returns the new tracks.
    func addTracks(_ tracks: [TrackToAdd]) throws -> [DeviceTrack]
    /// Removes tracks (files + database entries).
    func removeTracks(paths: [String]) throws
    /// Sets saved positions (ms) for the given track paths so the iPod resumes there.
    func writeBookmarks(_ bookmarks: [String: UInt32]) throws
}
