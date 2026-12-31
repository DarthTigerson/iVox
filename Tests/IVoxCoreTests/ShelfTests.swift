import Foundation
import Testing
@testable import IVoxCore

func shelfBook(_ id: String, _ title: String, series: [(String, String?)] = [], duration: Double = 3600,
               size: Int64 = 0) -> ABSBook {
    ABSBook(id: id, title: title, author: "A", duration: duration, chapters: [], audioFiles: [], sizeBytes: size,
            series: series.map { ABSSeriesRef(name: $0.0, sequence: $0.1) })
}

func shelfProgress(_ id: String, _ p: Double, finished: Bool = false, lastUpdate: Int64 = 0) -> ABSProgress {
    ABSProgress(libraryItemId: id, currentTime: p * 3600, duration: 3600, progress: p, isFinished: finished,
                lastUpdate: lastUpdate)
}

@Suite struct ShelfTests {

    @Test func testGroupingSinglesAndStatus() {
        let books = [
            shelfBook("s1", "Standalone"),
            shelfBook("e2", "Caliban's War", series: [("The Expanse", "2")]),
            shelfBook("solo", "Only One", series: [("Lonely Series", "1")]),
            shelfBook("e1", "Leviathan Wakes", series: [("The Expanse", "1"), ("Other", "9")]),
        ]
        let progress = ["e1": shelfProgress("e1", 1, finished: true), "e2": shelfProgress("e2", 0.4)]
        #expect(Shelf.status(books[0], progress: progress) == .unread)
        #expect(Shelf.status(books[1], progress: progress) == .reading)
        #expect(Shelf.status(books[3], progress: progress) == .finished)
        // progress entry with 0 progress is still unread
        #expect(Shelf.status(books[0], progress: ["s1": shelfProgress("s1", 0)]) == .unread)

        let items = Shelf.items(books, progress: progress, filter: .all)
        // stack sits where its first book is in library order; books in sequence order; 1-book series is a single
        #expect(items == [.single(books[0]),
                          .series(name: "The Expanse", books: [books[3], books[1]]),
                          .single(books[2])])
        #expect(items.map(\.id) == ["s1", "series:The Expanse", "solo"])
        #expect(Shelf.finishedCount(books, progress: progress) == 1)
        #expect(Shelf.items([], progress: [:], filter: .all) == [])
    }

    @Test func testSeriesSortedBySequence() {
        let books = [
            shelfBook("c", "Zeta Side Story", series: [("S", nil)]),
            shelfBook("b", "Ten", series: [("S", "10")]),
            shelfBook("a", "Alpha Side Story", series: [("Other", "1"), ("S", nil)]),
            shelfBook("d", "One and a half", series: [("S", "1.5")]),
            shelfBook("e", "Two", series: [("S", "2")]),
            shelfBook("f", "One", series: [("S", "1")]),
        ]
        #expect(Shelf.sortedBySequence(books, series: "S").map(\.id) == ["f", "d", "e", "b", "a", "c"])
    }

    @Test func testFilterKeepsStackIfAnyMatches() {
        let books = [
            shelfBook("x1", "X1", series: [("X", "1")]),
            shelfBook("x2", "X2", series: [("X", "2")]),
            shelfBook("y1", "Y1", series: [("Y", "1")]),
            shelfBook("y2", "Y2", series: [("Y", "2")]),
            shelfBook("s", "Single"),
            shelfBook("r", "Reading single"),
        ]
        let progress = ["x1": shelfProgress("x1", 1, finished: true), "x2": shelfProgress("x2", 0.2),
                        "r": shelfProgress("r", 0.5)]
        #expect(Shelf.items(books, progress: progress, filter: .reading) ==
                [.series(name: "X", books: [books[0], books[1]]), .single(books[5])])
        #expect(Shelf.items(books, progress: progress, filter: .finished) ==
                [.series(name: "X", books: [books[0], books[1]])])
        #expect(Shelf.items(books, progress: progress, filter: .unread) ==
                [.series(name: "Y", books: [books[2], books[3]]), .single(books[4])])
        #expect(ReadFilter.allCases == [.all, .reading, .unread, .finished])
        #expect(ReadFilter.reading.matches(.reading) && !ReadFilter.reading.matches(.unread) && ReadFilter.all.matches(.finished))
    }
}
