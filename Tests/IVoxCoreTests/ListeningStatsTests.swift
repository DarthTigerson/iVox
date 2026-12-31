import Foundation
import Testing
@testable import IVoxCore

private let cal: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }()
private func day(_ d: Int) -> Date { cal.date(from: DateComponents(year: 2026, month: 12, day: d, hour: 12))! }

private func entry(_ d: Int, _ seconds: Double) -> SyncLogEntry {
    SyncLogEntry(date: day(d), listened: seconds, books: [], errors: [])
}

@Test func minutesPerDayCoversLastSevenDaysOldestFirst() {
    let e = [entry(25, 600), entry(31, 1200), entry(31, 300), entry(10, 9999)]
    let days = ListeningStats.minutesPerDay(e, endingOn: day(31), days: 7, calendar: cal)
    #expect(days.count == 7)
    #expect(days.first?.minutes == 10)       // Dec 25
    #expect(days.last?.minutes == 25)        // Dec 31: 20 + 5
    #expect(days.dropFirst().dropLast().allSatisfy { $0.minutes == 0 })
}

@Test func streakCountsConsecutiveDaysEndingTodayOrYesterday() {
    #expect(ListeningStats.streak([entry(29, 60), entry(30, 60), entry(31, 60)], today: day(31), calendar: cal) == 3)
    #expect(ListeningStats.streak([entry(29, 60), entry(30, 60)], today: day(31), calendar: cal) == 2)   // not broken until a full day missed
    #expect(ListeningStats.streak([entry(28, 60), entry(31, 60)], today: day(31), calendar: cal) == 1)
    #expect(ListeningStats.streak([entry(31, 0)], today: day(31), calendar: cal) == 0)                   // a sync with no listening doesn't count
}

@Test func syncLogPersistsNewestFirst() throws {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("ivox-log-\(UUID().uuidString).json")
    let log = SyncLog(url: url)
    try log.append(entry(30, 60))
    try log.append(entry(31, 120))
    #expect(log.load().map(\.listened) == [120, 60])
}

@Test func syncLogEntryFromReport() {
    let r = BookSyncResult(libraryItemId: "li_1", devicePosition: 720, finishedChapters: [0], isFinished: false, listened: 720,
                           progressToPush: nil, session: nil, bookmarksToWrite: [:])
    let e = SyncLogEntry(report: SyncReport(results: [r], errors: ["x"], date: day(31)), titles: ["li_1": "Book"])
    #expect(e.listened == 720)
    #expect(e.books == [SyncLogEntry.Book(libraryItemId: "li_1", title: "Book", listened: 720, position: 720, finishedChapters: [0], isFinished: false)])
    #expect(e.errors == ["x"])
}
