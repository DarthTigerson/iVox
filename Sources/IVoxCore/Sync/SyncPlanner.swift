import Foundation

/// One chapter file of a book as it sits on the device.
public struct DeviceChapter: Codable, Sendable, Equatable {
    public var index: Int
    public var path: String          // matches DeviceTrack.path / TrackStats.path
    public var bookStart: Double     // seconds from start of book
    public var duration: Double      // seconds
    /// Track title on the iPod (what VoiceOver says); used to re-register the track after a Finder sync.
    public var title: String?

    public init(index: Int, path: String, bookStart: Double, duration: Double, title: String? = nil) {
        self.index = index; self.path = path; self.bookStart = bookStart; self.duration = duration; self.title = title
    }
}

/// A book iVox put on the device, with its chapter files in order.
public struct BookOnDevice: Codable, Sendable, Equatable {
    public var libraryItemId: String
    public var title: String
    public var author: String
    public var duration: Double
    public var chapters: [DeviceChapter]

    public init(libraryItemId: String, title: String, author: String, duration: Double, chapters: [DeviceChapter]) {
        self.libraryItemId = libraryItemId; self.title = title; self.author = author
        self.duration = duration; self.chapters = chapters
    }
}

/// What iVox saw and sent at the end of the last sync.
public struct SyncSnapshot: Codable, Sendable, Equatable {
    public var stats: [String: TrackStats]        // by track path
    public var pushedPosition: [String: Double]   // by libraryItemId, seconds
    public var syncedAt: Date

    public init(stats: [String: TrackStats], pushedPosition: [String: Double], syncedAt: Date) {
        self.stats = stats; self.pushedPosition = pushedPosition; self.syncedAt = syncedAt
    }
}

public struct BookSyncResult: Sendable, Equatable {
    public var libraryItemId: String
    public var devicePosition: Double
    public var finishedChapters: [Int]
    public var isFinished: Bool
    public var listened: Double
    public var progressToPush: ABSProgress?
    public var session: ListeningSession?
    public var bookmarksToWrite: [String: UInt32]
}

public enum SyncPlanner {
    /// A chapter whose bookmark is this close to its end counts as finished.
    static let endTolerance: Double = 2
    /// Positions closer than this are treated as equal.
    static let positionTolerance: Double = 1

    public static func plan(book: BookOnDevice, stats: [String: TrackStats], previous: SyncSnapshot?,
                            server: ABSProgress?, now: Date, newSessionId: () -> String) -> BookSyncResult {
        let id = book.libraryItemId
        let zero = { (p: String) in TrackStats(path: p, playCount: 0, skipCount: 0, bookmarkMs: 0) }
        let previousPushed = previous?.pushedPosition[id]

        func nearEnd(_ s: TrackStats, _ c: DeviceChapter) -> Bool {
            Double(s.bookmarkMs) / 1000 >= c.duration - endTolerance
        }

        // Finished chapters (cumulative state on the device).
        var finished: [Int] = []
        // Latest chapter whose stats changed since the last sync, and where it puts the book.
        var changedPosition: Double?
        for c in book.chapters {
            let s = stats[c.path] ?? zero(c.path)
            let before = previous?.stats[c.path] ?? zero(c.path)
            let completed = s.playCount > 0 || nearEnd(s, c)
            if completed { finished.append(c.index) }
            let changed = s.playCount != before.playCount || s.bookmarkMs != before.bookmarkMs
            if changed {
                let justCompleted = s.playCount > before.playCount || nearEnd(s, c)
                changedPosition = (justCompleted && (s.bookmarkMs == 0 || nearEnd(s, c)))
                    ? c.bookStart + c.duration
                    : c.bookStart + Double(s.bookmarkMs) / 1000
            }
        }

        let baseline = previousPushed ?? server?.currentTime ?? 0
        let isFinished = book.chapters.last.map { finished.contains($0.index) } ?? false
        let position = min(changedPosition ?? baseline, book.duration)
        let listened = max(0, position - baseline)

        // Did someone move the book on the server (e.g. phone) since our last sync?
        var serverWins = false
        if let previous, let server,
           server.lastUpdate > Int64(previous.syncedAt.timeIntervalSince1970 * 1000),
           abs(server.currentTime - (previousPushed ?? -.infinity)) > positionTolerance {
            serverWins = true
        }

        var bookmarks: [String: UInt32] = [:]
        var push: ABSProgress?
        if serverWins, let server {
            if let c = book.chapters.last(where: { server.currentTime >= $0.bookStart }) {
                let offset = max(0, min(server.currentTime - c.bookStart, c.duration))
                bookmarks[c.path] = UInt32((offset * 1000).rounded())
            }
        } else if server?.isFinished == true && !isFinished {
            // ABS resets position to 0 on isFinished:false — never un-finish a book from the iPod.
        } else {
            let reference = server?.currentTime ?? previousPushed ?? 0
            if abs(position - reference) > positionTolerance || isFinished != (server?.isFinished ?? false) {
                push = ABSProgress(libraryItemId: id, currentTime: position, duration: book.duration,
                                   progress: isFinished ? 1 : (book.duration > 0 ? position / book.duration : 0),
                                   isFinished: isFinished, lastUpdate: Int64(now.timeIntervalSince1970 * 1000))
            }
        }

        // ABS also moves the book's position to a session's currentTime, so when the server
        // won, end the session at the server position (listening time is still counted).
        let sessionEnd = serverWins ? (server?.currentTime ?? position) : position
        let session: ListeningSession? = listened >= 1
            ? ListeningSession(id: newSessionId(), libraryItemId: id, displayTitle: book.title, displayAuthor: book.author,
                               duration: book.duration, startTime: max(0, sessionEnd - listened), currentTime: sessionEnd,
                               timeListening: listened, date: now)
            : nil

        return BookSyncResult(libraryItemId: id, devicePosition: position, finishedChapters: finished,
                              isFinished: isFinished, listened: listened, progressToPush: push,
                              session: session, bookmarksToWrite: bookmarks)
    }
}
