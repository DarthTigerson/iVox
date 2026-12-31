import Foundation
import Testing
@testable import IVoxCore

// Book: 3 chapters of 600 s each (0, 600, 1200), total 1800 s.
private let book = BookOnDevice(
    libraryItemId: "li_1", title: "Book", author: "Author", duration: 1800,
    chapters: (0..<3).map { DeviceChapter(index: $0, path: "/c\($0).m4a", bookStart: Double($0) * 600, duration: 600) })

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
private let t1 = t0.addingTimeInterval(86_400)

private func stats(_ v: [(play: UInt32, bm: UInt32)]) -> [String: TrackStats] {
    var d: [String: TrackStats] = [:]
    for (i, s) in v.enumerated() { d["/c\(i).m4a"] = TrackStats(path: "/c\(i).m4a", playCount: s.play, skipCount: 0, bookmarkMs: s.bm) }
    return d
}

private func ms(_ d: Date) -> Int64 { Int64(d.timeIntervalSince1970 * 1000) }

private func plan(_ s: [String: TrackStats], previous: SyncSnapshot?, server: ABSProgress?) -> BookSyncResult {
    SyncPlanner.plan(book: book, stats: s, previous: previous, server: server, now: t1, newSessionId: { "sess-1" })
}

@Test func firstSyncReportsPosition() {
    // Listened 5 min into chapter 0, server at 0.
    let r = plan(stats([(0, 300_000), (0, 0), (0, 0)]), previous: nil,
                 server: ABSProgress(libraryItemId: "li_1", currentTime: 0, duration: 1800, progress: 0, isFinished: false, lastUpdate: ms(t0)))
    #expect(r.devicePosition == 300)
    #expect(r.listened == 300)
    #expect(r.progressToPush?.currentTime == 300)
    #expect(r.progressToPush?.isFinished == false)
    #expect(r.session?.timeListening == 300)
    #expect(r.session?.startTime == 0)
    #expect(r.session?.currentTime == 300)
    #expect(r.session?.id == "sess-1")
    #expect(r.bookmarksToWrite.isEmpty)
}

@Test func chapterFinishedByPlayCount() {
    // Chapter 0 played through (playCount 1, bookmark reset), chapter 1 not started.
    let r = plan(stats([(1, 0), (0, 0), (0, 0)]), previous: nil, server: nil)
    #expect(r.finishedChapters == [0])
    #expect(r.devicePosition == 600)
}

@Test func listenedAcrossChapters() {
    let prev = SyncSnapshot(stats: stats([(0, 300_000), (0, 0), (0, 0)]), pushedPosition: ["li_1": 300], syncedAt: t0)
    // Finished ch0, finished ch1, 2 min into ch2.
    let r = plan(stats([(1, 0), (1, 0), (0, 120_000)]), previous: prev, server: nil)
    #expect(r.finishedChapters == [0, 1])
    #expect(r.devicePosition == 1320)
    #expect(r.listened == 1020)
}

@Test func rewindCountsZero() {
    let prev = SyncSnapshot(stats: stats([(0, 500_000), (0, 0), (0, 0)]), pushedPosition: ["li_1": 500], syncedAt: t0)
    let r = plan(stats([(0, 100_000), (0, 0), (0, 0)]), previous: prev, server: nil)
    #expect(r.devicePosition == 100)
    #expect(r.listened == 0)
    #expect(r.session == nil)
    #expect(r.progressToPush?.currentTime == 100)
}

@Test func secondSyncIsNoOp() {
    let s = stats([(0, 300_000), (0, 0), (0, 0)])
    let prev = SyncSnapshot(stats: s, pushedPosition: ["li_1": 300], syncedAt: t0)
    let r = plan(s, previous: prev,
                 server: ABSProgress(libraryItemId: "li_1", currentTime: 300, duration: 1800, progress: 300.0 / 1800, isFinished: false, lastUpdate: ms(t0)))
    #expect(r.listened == 0)
    #expect(r.session == nil)
    #expect(r.progressToPush == nil)
    #expect(r.bookmarksToWrite.isEmpty)
}

@Test func serverNewerWins() {
    let prev = SyncSnapshot(stats: stats([(0, 300_000), (0, 0), (0, 0)]), pushedPosition: ["li_1": 300], syncedAt: t0)
    // Phone moved book to 700 s (ch1 +100 s) after last sync; iPod also listened 60 s more in ch0.
    let server = ABSProgress(libraryItemId: "li_1", currentTime: 700, duration: 1800, progress: 700.0 / 1800, isFinished: false,
                             lastUpdate: ms(t0.addingTimeInterval(3600)))
    let r = plan(stats([(0, 360_000), (0, 0), (0, 0)]), previous: prev, server: server)
    #expect(r.progressToPush == nil)
    #expect(r.bookmarksToWrite == ["/c1.m4a": 100_000])
    #expect(r.listened == 60)          // iPod listening still counted
    #expect(r.session?.timeListening == 60)
    #expect(r.session?.currentTime == 700)   // a session moves ABS position; keep the server's
}

@Test func neverUnfinishABookTheServerMarksFinished() {
    // ABS says finished (PATCH isFinished:false would reset it to 0); iPod is mid-book.
    let server = ABSProgress(libraryItemId: "li_1", currentTime: 1800, duration: 1800, progress: 1, isFinished: true, lastUpdate: ms(t0))
    let r = plan(stats([(0, 300_000), (0, 0), (0, 0)]), previous: nil, server: server)
    #expect(r.progressToPush == nil)
    #expect(r.session == nil)
}

@Test func bookFinished() {
    let r = plan(stats([(1, 0), (1, 0), (1, 0)]), previous: nil, server: nil)
    #expect(r.isFinished)
    #expect(r.devicePosition == 1800)
    #expect(r.progressToPush?.isFinished == true)
    #expect(r.progressToPush?.progress == 1)
}

@Test func bookmarkNearEndCountsAsFinished() {
    let r = plan(stats([(0, 599_000), (0, 0), (0, 0)]), previous: nil, server: nil)
    #expect(r.finishedChapters == [0])
}
