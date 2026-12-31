import Foundation
import Testing
@testable import IVoxCore

private func file(_ i: Int, _ name: String, _ d: Double, codec: String = "mp3") -> ABSAudioFile {
    ABSAudioFile(ino: "ino\(i)", index: i, filename: name, duration: d, codec: codec, sizeBytes: 1000)
}

private func book(files: [ABSAudioFile], chapters: [(Double, Double, String)]) -> ABSBook {
    ABSBook(id: "li-1", title: "Book", author: "Author", duration: files.reduce(0) { $0 + $1.duration },
            chapters: chapters.enumerated().map { ABSChapter(id: $0.offset, start: $0.element.0, end: $0.element.1, title: $0.element.2) },
            audioFiles: files, sizeBytes: 3000)
}

private func approx(_ a: Double, _ b: Double, _ tol: Double = 1e-6) -> Bool { abs(a - b) <= tol }

@Suite struct ChapterPlanTests {

    @Test func testPlanM4bSplitsOnChapters() {
        let b = book(files: [file(1, "book.m4b", 300, codec: "aac")],
                     chapters: [(0, 100, "One"), (100, 220.5, "Two"), (220.5, 300, "Three")])
        let plan = ChapterPlanner.plan(for: b)
        #expect(plan.count == 3)
        #expect(plan.map(\.title) == ["One", "Two", "Three"])
        #expect(plan.map(\.chapterIndex) == [0, 1, 2])
        #expect(plan.allSatisfy { $0.segments.count == 1 && $0.segments[0].fileIndex == 0 && !$0.isWholeFile })
        #expect(plan[1].segments[0] == ChapterSegment(fileIndex: 0, start: 100, end: 220.5))
        #expect(approx(plan[1].bookStart, 100))
        #expect(approx(plan[1].duration, 120.5))
        #expect(approx(plan[2].duration, 79.5))
    }

    @Test func testPlanMp3PerChapterIsWholeFile() {
        // ABS chapter times drift slightly from real file lengths (within 0.5 s)
        let b = book(files: [file(1, "01.mp3", 100.2), file(2, "02.mp3", 99.9), file(3, "03.mp3", 50)],
                     chapters: [(0, 100, "A"), (100, 200.3, "B"), (200.3, 250.1, "C")])
        let plan = ChapterPlanner.plan(for: b)
        #expect(plan.count == 3)
        #expect(plan.allSatisfy { $0.isWholeFile })
        #expect(plan.map { $0.segments.map(\.fileIndex) } == [[0], [1], [2]])
        // whole-file items use the real file bounds
        #expect(plan[0].segments[0] == ChapterSegment(fileIndex: 0, start: 0, end: 100.2))
        #expect(approx(plan[1].bookStart, 100.2))
        #expect(approx(plan[1].duration, 99.9))
        #expect(approx(plan[2].bookStart, 200.1))
    }

    @Test func testPlanChapterSpanningTwoFiles() {
        // files: [0,100) [100,200) [200,300); chapters: [0,60) [60,150) [150,300)
        let b = book(files: [file(1, "a.mp3", 100), file(2, "b.mp3", 100), file(3, "c.mp3", 100)],
                     chapters: [(0, 60, "Ch1"), (60, 150, "Ch2"), (150, 300, "Ch3")])
        let plan = ChapterPlanner.plan(for: b)
        #expect(plan.count == 3)
        #expect(plan[0].segments == [ChapterSegment(fileIndex: 0, start: 0, end: 60)])
        #expect(!plan[0].isWholeFile)
        #expect(plan[1].segments == [ChapterSegment(fileIndex: 0, start: 60, end: 100),
                                     ChapterSegment(fileIndex: 1, start: 0, end: 50)])
        #expect(approx(plan[1].duration, 90))
        #expect(approx(plan[1].bookStart, 60))
        #expect(!plan[1].isWholeFile)
        #expect(plan[2].segments == [ChapterSegment(fileIndex: 1, start: 50, end: 100),
                                     ChapterSegment(fileIndex: 2, start: 0, end: 100)])
        #expect(approx(plan[2].duration, 150))
        // durations add up to the whole book
        #expect(approx(plan.reduce(0) { $0 + $1.duration }, 300))
    }

    @Test func testPlanNoChapters() {
        let b = book(files: [file(1, "01 - Intro.mp3", 30), file(2, "02 - Le Début.mp3", 40.5)], chapters: [])
        let plan = ChapterPlanner.plan(for: b)
        #expect(plan.count == 2)
        #expect(plan.map(\.title) == ["01 - Intro", "02 - Le Début"])
        #expect(plan.allSatisfy { $0.isWholeFile })
        #expect(plan[1].segments == [ChapterSegment(fileIndex: 1, start: 0, end: 40.5)])
        #expect(approx(plan[1].bookStart, 30))
        #expect(approx(plan[1].duration, 40.5))
    }

    @Test func testPlanSortsFilesByIndex() {
        let b = book(files: [file(2, "02.mp3", 20), file(1, "01.mp3", 10)], chapters: [])
        let plan = ChapterPlanner.plan(for: b)
        #expect(plan.map(\.title) == ["01", "02"])
        // fileIndex refers to the position in index-sorted order
        #expect(plan.map { $0.segments[0].fileIndex } == [0, 1])
    }

    @Test func testPlanIgnoresSliversAtFileBoundaries() {
        // chapter 2 starts 0.3 s before the file boundary: no 0.3 s segment of file 0
        let b = book(files: [file(1, "a.mp3", 100), file(2, "b.mp3", 100)],
                     chapters: [(0, 99.7, "One"), (99.7, 200, "Two")])
        let plan = ChapterPlanner.plan(for: b)
        #expect(plan.count == 2)
        #expect(plan.allSatisfy { $0.isWholeFile })
        #expect(plan[1].segments == [ChapterSegment(fileIndex: 1, start: 0, end: 100)])
    }

    @Test func testPlanCoversUncoveredHeadAndTail() {
        // chapters leave 2 s at the start and 5 s at the end uncovered; no audio is dropped
        let b = book(files: [file(1, "book.m4b", 100, codec: "aac")],
                     chapters: [(2, 50, "One"), (50, 95, "Two")])
        let plan = ChapterPlanner.plan(for: b)
        #expect(plan[0].segments == [ChapterSegment(fileIndex: 0, start: 0, end: 50)])
        #expect(plan[1].segments == [ChapterSegment(fileIndex: 0, start: 50, end: 100)])
    }

    @Test func testPlanDropsChaptersPastEndAndEmptyTitles() {
        let b = book(files: [file(1, "book.m4b", 100, codec: "aac")],
                     chapters: [(0, 60, ""), (60, 100, "Two"), (100, 120, "Ghost")])
        let plan = ChapterPlanner.plan(for: b)
        #expect(plan.count == 2)
        #expect(plan[0].title == "Chapter 1")
        #expect(plan.map(\.chapterIndex) == [0, 1])
    }

    @Test func testPlanNoFiles() {
        #expect(ChapterPlanner.plan(for: book(files: [], chapters: [(0, 10, "x")])).isEmpty)
    }
}
