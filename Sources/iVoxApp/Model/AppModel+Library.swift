import Foundation
import IVoxCore

extension AppModel {
    /// The most recently progressed, unfinished book in the current library.
    var continueListening: ABSBook? {
        let ids = Set(books.map(\.id))
        guard let p = progress.values
            .filter({ !$0.isFinished && $0.progress > 0 && ids.contains($0.libraryItemId) })
            .max(by: { $0.lastUpdate < $1.lastUpdate }) else { return nil }
        return books.first { $0.id == p.libraryItemId }
    }

    /// Re-reads the user's progress (after a sync changed it).
    func refreshProgress() async {
        guard let session, let all = try? await session.withClient({ try await $0.mediaProgress() }) else { return }
        Task { await refreshServerStats() }
        progress = Dictionary(all.map { ($0.libraryItemId, $0) }, uniquingKeysWith: { a, b in a.lastUpdate >= b.lastUpdate ? a : b })
    }

    /// Re-reads server listening stats (all devices, including iPod sessions iVox reported).
    func refreshServerStats() async {
        guard let session else { return }
        if let s = try? await session.withClient({ try await $0.listeningStats() }) { serverStats = s }
    }

    /// Last 7 days of listening: server stats when available, else what iVox synced off the iPod.
    var weekDays: [ListeningStats.Day] {
        if let s = serverStats { return ListeningStats.minutesPerDay(serverDays: s.days, endingOn: Date()) }
        return ListeningStats.minutesPerDay(log, endingOn: Date())
    }
    var streakDays: Int {
        if let s = serverStats { return ListeningStats.streak(serverDays: s.days, today: Date()) }
        return ListeningStats.streak(log, today: Date())
    }
    var todayMinutes: Double { weekDays.last?.minutes ?? 0 }

    /// Fetches chapters for the hero so it can say "Chapter 8 of 21".
    func loadHeroDetail() async {
        guard let hero = continueListening, let session else { heroDetail = nil; return }
        if heroDetail?.id == hero.id { return }
        heroDetail = try? await session.withClient { try await $0.book(id: hero.id) }
    }

    /// "Chapter 8 of 21" for a position in a book with chapters (nil without chapters).
    static func chapterLabel(position: Double, chapters: [ABSChapter]) -> String? {
        guard !chapters.isEmpty else { return nil }
        let i = chapters.lastIndex { position >= $0.start } ?? 0
        return "Chapter \(i + 1) of \(chapters.count)"
    }

    /// Why `book` can't be added right now, nil when it can.
    func addBlocker(for book: ABSBook) -> AddBlocker? {
        if !isLoggedIn { return .notSignedIn }
        guard let device else { return .noDevice }
        if device.contains(book.id) { return .onDevice }
        if let phase = installs[book.id], phase.isActive { return .installing }
        let free = device.freeBytes - reservedBytes
        let needed = estimatedSize(book)
        if needed > free { return .tooBig(needed: needed, free: max(0, free)) }
        return nil
    }

    /// Encoding chosen in Settings › Audio for iPod.
    var audioQuality: AudioQuality { audioQualitySetting == .compact ? .compact : .original }

    /// Expected size on the iPod with the current audio setting.
    func estimatedSize(_ book: ABSBook) -> Int64 { BookPreparer.estimatedBytes(book, quality: audioQuality) }

    /// Space the adds in progress will take.
    var reservedBytes: Int64 {
        installs.compactMap { id, phase in phase.isActive ? books.first { $0.id == id }.map(estimatedSize) : nil }.reduce(0, +)
    }

    func readStatus(_ book: ABSBook) -> ReadStatus { Shelf.status(book, progress: progress) }
}

extension AppModel {
    /// Books of `series` (grouped under their first series, like the shelf) in reading order.
    func books(inSeries series: String) -> [ABSBook] {
        Shelf.sortedBySequence(books.filter { $0.series.first?.name == series }, series: series)
    }

    /// Opens a series page in the Library.
    func openSeries(_ name: String) {
        librarySeries = name
        selection = .library
    }
}

extension ABSBook {
    /// "#3" for its place in `series`, nil without a sequence.
    func sequenceLabel(in series: String) -> String? {
        self.series.first { $0.name == series }?.sequence.flatMap { $0.isEmpty ? nil : "#\($0)" }
    }
}
