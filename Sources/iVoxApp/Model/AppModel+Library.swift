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
        progress = Dictionary(all.map { ($0.libraryItemId, $0) }, uniquingKeysWith: { a, b in a.lastUpdate >= b.lastUpdate ? a : b })
    }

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
        let reserved = installs.compactMap { id, phase in phase.isActive ? books.first { $0.id == id }?.sizeBytes : nil }.reduce(0, +)
        let free = device.freeBytes - reserved
        if book.sizeBytes > free { return .tooBig(needed: book.sizeBytes, free: max(0, free)) }
        return nil
    }
}
