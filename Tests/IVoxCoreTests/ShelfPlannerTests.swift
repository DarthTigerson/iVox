import Foundation
import Testing
@testable import IVoxCore

private func onDevice(_ id: String) -> BookOnDevice {
    BookOnDevice(libraryItemId: id, title: id, author: "A", duration: 1, chapters: [])
}

private let mb: Int64 = 1_000_000

@Suite struct ShelfPlannerTests {

    @Test func testUpNextIsNextUnreadInSeries() {
        let s1 = shelfBook("s1", "One", series: [("S", "1")])
        let s2 = shelfBook("s2", "Two", series: [("S", "2")])
        let s3 = shelfBook("s3", "Three", series: [("S", "3")])
        let s4 = shelfBook("s4", "Four", series: [("S", "4")])
        let solo = shelfBook("solo", "Solo")
        let library = [s4, solo, s2, s3, s1]   // library order is not sequence order
        let progress = ["s1": shelfProgress("s1", 1, finished: true)]

        #expect(ShelfPlanner.upNext(finished: s1, library: library, progress: progress, onDevice: []) == s2)
        // already on the iPod → skip it
        #expect(ShelfPlanner.upNext(finished: s1, library: library, progress: progress, onDevice: ["s2"]) == s3)
        // already finished → skip it
        let p2 = progress.merging(["s2": shelfProgress("s2", 1, finished: true)]) { $1 }
        #expect(ShelfPlanner.upNext(finished: s1, library: library, progress: p2, onDevice: []) == s3)
        // last book of the series, or not in a series → nothing
        #expect(ShelfPlanner.upNext(finished: s4, library: library, progress: progress, onDevice: []) == nil)
        #expect(ShelfPlanner.upNext(finished: solo, library: library, progress: progress, onDevice: []) == nil)
    }

    @Test func testReadyToRemoveOnlyFinished() {
        let books = [onDevice("done"), onDevice("reading"), onDevice("unknown"), onDevice("done2")]
        let progress = ["done": shelfProgress("done", 1, finished: true), "reading": shelfProgress("reading", 0.5),
                        "done2": shelfProgress("done2", 1, finished: true)]
        #expect(ShelfPlanner.readyToRemove(onDevice: books, progress: progress).map(\.libraryItemId) == ["done", "done2"])
        #expect(ShelfPlanner.readyToRemove(onDevice: [], progress: progress) == [])
    }

    @Test func testFillOrderAndCapacity() {
        let library = [
            shelfBook("r-old", "Reading old", size: 100 * mb),
            shelfBook("r-new", "Reading new", series: [("S", "1")], size: 100 * mb),
            shelfBook("r-big", "Reading huge", size: 5000 * mb),
            shelfBook("s2", "S two", series: [("S", "2")], size: 50 * mb),
            shelfBook("s3", "S three", series: [("S", "3")], size: 50 * mb),
            shelfBook("t1", "T one", series: [("T", "1")], size: 60 * mb),
            shelfBook("t2", "T two", series: [("T", "2")], size: 60 * mb),
            shelfBook("t3", "T three", series: [("T", "3")], size: 60 * mb),
            shelfBook("u", "Unread single", size: 1 * mb),
            shelfBook("on", "Reading, on iPod", size: 10 * mb),
        ]
        let progress = [
            "r-old": shelfProgress("r-old", 0.3, lastUpdate: 100),
            "r-new": shelfProgress("r-new", 0.3, lastUpdate: 300),
            "r-big": shelfProgress("r-big", 0.3, lastUpdate: 200),
            "t1": shelfProgress("t1", 1, finished: true, lastUpdate: 50),
            "on": shelfProgress("on", 0.3, lastUpdate: 999),
        ]
        // reading by lastUpdate desc (huge one skipped, it doesn't fit), then the next unread of S and T.
        // Never the unread single, nor the second unread of a series, nor what's already on the iPod.
        let plan = ShelfPlanner.fill(freeBytes: 2000 * mb, library: library, progress: progress, onDevice: ["on"],
                                     quality: .original)
        #expect(plan.map(\.id) == ["r-new", "r-old", "s2", "t2"])

        // capacity: 20 MB reserve leaves 230 MB → r-new, r-old fit; s2 (50) doesn't, t2 (60) doesn't either
        let tight = ShelfPlanner.fill(freeBytes: 250 * mb, library: library, progress: progress, onDevice: ["on"],
                                      quality: .original)
        #expect(tight.map(\.id) == ["r-new", "r-old"])
        // a smaller later item still gets in when a bigger one is skipped
        let skip = ShelfPlanner.fill(freeBytes: 175 * mb, library: library, progress: progress, onDevice: ["on"],
                                     quality: .original)
        #expect(skip.map(\.id) == ["r-new", "s2"])

        // compact sizes follow duration (3600 s → ~29 MB each), so the huge book fits too
        let compact = ShelfPlanner.fill(freeBytes: 2000 * mb, library: library, progress: progress, onDevice: ["on"],
                                        quality: .compact)
        #expect(compact.map(\.id) == ["r-new", "r-big", "r-old", "s2", "t2"])
    }

    @Test func testFillNothingFits() {
        let library = [shelfBook("r", "Reading", size: 100 * mb), shelfBook("n", "Next", series: [("S", "2")], size: 1 * mb)]
        let progress = ["r": shelfProgress("r", 0.5)]
        #expect(ShelfPlanner.fill(freeBytes: 50 * mb, library: library, progress: progress, onDevice: [], quality: .original) == [])
        #expect(ShelfPlanner.fill(freeBytes: 10 * mb, library: library, progress: progress, onDevice: [], quality: .original) == [])
        #expect(ShelfPlanner.fill(freeBytes: -1, library: library, progress: progress, onDevice: [], quality: .original) == [])
        #expect(ShelfPlanner.fill(freeBytes: 10_000 * mb, library: [], progress: [:], onDevice: [], quality: .original) == [])
        // nothing being read → nothing to fill with
        #expect(ShelfPlanner.fill(freeBytes: 10_000 * mb, library: library, progress: [:], onDevice: [], quality: .original) == [])
    }
}
