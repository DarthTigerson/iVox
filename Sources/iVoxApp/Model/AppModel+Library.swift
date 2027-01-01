import Foundation
import IVoxCore

extension AppModel {
    /// The most recently progressed, unfinished book in the current library.
    var continueListening: ABSBook? { heroBooks.first }

    /// Books being listened to (Shelf status "reading"), most recently listened first: the hero's pages.
    var heroBooks: [ABSBook] {
        Array(books.filter { readStatus($0) == .reading }
            .sorted { (progress[$0.id]?.lastUpdate ?? 0) > (progress[$1.id]?.lastUpdate ?? 0) }
            .prefix(Self.heroPageLimit))
    }
    static let heroPageLimit = 10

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
    var weekDays: [ListeningStats.Day] { listeningDays(7) }

    /// Last `count` days of listening, oldest first (server stats, else the iPod sync log).
    func listeningDays(_ count: Int) -> [ListeningStats.Day] {
        if let s = serverStats { return ListeningStats.minutesPerDay(serverDays: s.days, endingOn: Date(), days: count) }
        return ListeningStats.minutesPerDay(log, endingOn: Date(), days: count)
    }

    /// ABS collections of the library. Failures are not fatal: the Collections scope just stays empty.
    func loadCollections(libraryId: String) async {
        guard let session else { return }
        collections = (try? await session.withClient { try await $0.collections(libraryId: libraryId) }) ?? []
    }

    /// ABS authors (bio and photo) of the library. Failures are not fatal: author pages fall back to initials.
    func loadAuthors(libraryId: String) async {
        guard let session else { return }
        authors = (try? await session.withClient { try await $0.authors(libraryId: libraryId) }) ?? []
    }

    /// The ABS author behind an author group, matched by name.
    func absAuthor(named name: String) -> ABSAuthor? { Browse.author(named: name, in: authors) }

    var streakDays: Int {
        if let s = serverStats { return ListeningStats.streak(serverDays: s.days, today: Date()) }
        return ListeningStats.streak(log, today: Date())
    }
    var todayMinutes: Double { weekDays.last?.minutes ?? 0 }

    /// Fetches chapters for a hero page so it can say "Chapter 8 of 21" (the first page when `id` is nil).
    func loadHeroDetail(_ id: String? = nil) async {
        guard let id = id ?? continueListening?.id, heroDetails[id] == nil, let session else { return }
        if let book = try? await session.withClient({ try await $0.book(id: id) }) { heroDetails[id] = book }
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
    func openSeries(_ name: String) { openDetail(.series(name)) }

    /// Opens a series / collection / author / narrator page in the Library.
    func openDetail(_ detail: LibraryDetail) {
        libraryDetail = detail
        selection = .library
    }

    /// The books a detail page lists, in its natural order (series: reading order; collection: collection order).
    func books(for detail: LibraryDetail) -> [ABSBook] {
        switch detail {
        case .series(let name): books(inSeries: name)
        case .collection(let id): collections.first { $0.id == id }.map { Browse.books(in: $0, from: books) } ?? []
        case .author(let name): group(name, by: .author)?.books ?? []
        case .narrator(let name): group(name, by: .narrator)?.books ?? []
        }
    }

    /// Title of a detail page.
    func title(for detail: LibraryDetail) -> String {
        switch detail {
        case .series(let name), .author(let name), .narrator(let name): name
        case .collection(let id): collections.first { $0.id == id }?.name ?? "Collection"
        }
    }

    private func group(_ name: String, by key: GroupKey) -> BookGroup? {
        Browse.groups(books, by: key).first { $0.name.caseInsensitiveCompare(name) == .orderedSame }
    }

    /// Series stacks for the Series scope (every series, even with one book), in library order.
    var seriesGroups: [BookGroup] {
        var order: [String] = []
        for b in books { if let s = b.series.first?.name, !order.contains(s) { order.append(s) } }
        return order.map { BookGroup(name: $0, books: books(inSeries: $0)) }
    }
}

extension ABSBook {
    /// "#3" for its place in `series`, nil without a sequence.
    func sequenceLabel(in series: String) -> String? {
        self.series.first { $0.name == series }?.sequence.flatMap { $0.isEmpty ? nil : "#\($0)" }
    }
}
