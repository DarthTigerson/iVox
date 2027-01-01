import Foundation

/// One sync, as shown in the Sync log and used for listening stats.
public struct SyncLogEntry: Codable, Sendable, Equatable, Identifiable {
    public struct Book: Codable, Sendable, Equatable {
        public var libraryItemId: String
        public var title: String
        public var listened: Double
        public var position: Double
        public var finishedChapters: [Int]
        public var isFinished: Bool
        public init(libraryItemId: String, title: String, listened: Double, position: Double, finishedChapters: [Int], isFinished: Bool) {
            self.libraryItemId = libraryItemId; self.title = title; self.listened = listened
            self.position = position; self.finishedChapters = finishedChapters; self.isFinished = isFinished
        }
    }

    public var id: UUID
    public var date: Date
    public var listened: Double      // seconds, all books
    public var books: [Book]
    public var errors: [String]
    /// What the automatic repair did ("Put back Elf Breeder after a Finder sync", …). Nil in older entries.
    public var notes: [String]?

    public init(id: UUID = UUID(), date: Date, listened: Double, books: [Book], errors: [String], notes: [String]? = nil) {
        self.id = id; self.date = date; self.listened = listened; self.books = books; self.errors = errors
        self.notes = notes
    }

    public init(report: SyncReport, titles: [String: String]) {
        self.init(date: report.date, listened: report.totalListened,
                  books: report.results.map {
                      Book(libraryItemId: $0.libraryItemId, title: titles[$0.libraryItemId] ?? $0.libraryItemId, listened: $0.listened,
                           position: $0.devicePosition, finishedChapters: $0.finishedChapters, isFinished: $0.isFinished)
                  },
                  errors: report.errors,
                  notes: Self.notes(for: report.repair))
    }

    static func notes(for r: RepairReport) -> [String]? {
        var n: [String] = []
        for t in r.restored { n.append("Repaired: put \(t) back on the iPod after a Finder sync") }
        for t in r.forgotten { n.append("\(t) was removed outside iVox") }
        if r.freedBytes > 0 {
            n.append("Cleaned up \(ByteCountFormatter.string(fromByteCount: r.freedBytes, countStyle: .file)) of leftover files")
        }
        return n.isEmpty ? nil : n
    }
}

public final class SyncLog: Sendable {
    public let url: URL
    public init(url: URL) { self.url = url }

    public static var `default`: SyncLog {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("iVox")
        return SyncLog(url: dir.appendingPathComponent("sync-log.json"))
    }

    /// Newest first.
    public func load() -> [SyncLogEntry] {
        guard let data = try? Data(contentsOf: url) else { return [] }
        let dec = JSONDecoder(); dec.dateDecodingStrategy = .iso8601
        return ((try? dec.decode([SyncLogEntry].self, from: data)) ?? []).sorted { $0.date > $1.date }
    }

    public func append(_ entry: SyncLogEntry) throws {
        var all = load()
        all.insert(entry, at: 0)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let enc = JSONEncoder(); enc.dateEncodingStrategy = .iso8601; enc.outputFormatting = .prettyPrinted
        try enc.encode(all).write(to: url, options: .atomic)
    }
}

/// Listening stats for the sidebar ("This week 5h 24m", streak). Days are the days iVox synced,
/// because iPods don't record when you listened.
public enum ListeningStats {
    public struct Day: Sendable, Equatable { public var date: Date; public var minutes: Double }

    /// `days` entries ending on `endingOn`, oldest first.
    public static func minutesPerDay(_ entries: [SyncLogEntry], endingOn end: Date, days: Int = 7, calendar: Calendar = .current) -> [Day] {
        let last = calendar.startOfDay(for: end)
        return (0..<days).reversed().map { back in
            let d = calendar.date(byAdding: .day, value: -back, to: last)!
            let secs = entries.filter { calendar.isDate($0.date, inSameDayAs: d) }.reduce(0) { $0 + $1.listened }
            return Day(date: d, minutes: secs / 60)
        }
    }

    static func dayKey(_ d: Date, _ calendar: Calendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// Same as `minutesPerDay` but from ABS server stats (`ABSListeningStats.days`), which cover all devices.
    public static func minutesPerDay(serverDays: [String: Double], endingOn end: Date, days: Int = 7, calendar: Calendar = .current) -> [Day] {
        let last = calendar.startOfDay(for: end)
        return (0..<days).reversed().map { back in
            let d = calendar.date(byAdding: .day, value: -back, to: last)!
            return Day(date: d, minutes: (serverDays[dayKey(d, calendar)] ?? 0) / 60)
        }
    }

    /// Streak from ABS server stats (today or yesterday counts as still running).
    public static func streak(serverDays: [String: Double], today: Date, calendar: Calendar = .current) -> Int {
        func has(_ d: Date) -> Bool { (serverDays[dayKey(d, calendar)] ?? 0) >= 1 }
        var d = calendar.startOfDay(for: today)
        if !has(d) { d = calendar.date(byAdding: .day, value: -1, to: d)! }
        var n = 0
        while has(d) { n += 1; d = calendar.date(byAdding: .day, value: -1, to: d)! }
        return n
    }

    /// Consecutive days with listening, ending today (or yesterday, so the streak isn't lost before today's sync).
    public static func streak(_ entries: [SyncLogEntry], today: Date, calendar: Calendar = .current) -> Int {
        let days = Set(entries.filter { $0.listened >= 1 }.map { calendar.startOfDay(for: $0.date) })
        var d = calendar.startOfDay(for: today)
        if !days.contains(d) { d = calendar.date(byAdding: .day, value: -1, to: d)! }
        var n = 0
        while days.contains(d) { n += 1; d = calendar.date(byAdding: .day, value: -1, to: d)! }
        return n
    }
}
