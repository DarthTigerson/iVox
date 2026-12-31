import Foundation

/// Suggestions for keeping a small iPod full of the right books. Pure: callers confirm and apply.
public enum ShelfPlanner {

    /// After `finished`, the next book of its (first) series in sequence order that isn't finished and
    /// isn't already on the iPod. Nil when the book is in no series or nothing follows it.
    public static func upNext(finished: ABSBook, library: [ABSBook], progress: [String: ABSProgress],
                              onDevice: Set<String>) -> ABSBook? {
        guard let series = finished.series.first?.name else { return nil }
        var members = library.filter { $0.series.first?.name == series && $0.id != finished.id }
        members.append(finished)
        let ordered = Shelf.sortedBySequence(members, series: series)
        guard let at = ordered.firstIndex(where: { $0.id == finished.id }) else { return nil }
        return ordered[(at + 1)...].first {
            !onDevice.contains($0.id) && Shelf.status($0, progress: progress) != .finished
        }
    }

    /// Books on the iPod that ABS marks finished, in device order.
    public static func readyToRemove(onDevice: [BookOnDevice], progress: [String: ABSProgress]) -> [BookOnDevice] {
        onDevice.filter { progress[$0.libraryItemId]?.isFinished == true }
    }

    /// Books to add so the free space is used well, in this order:
    /// 1. books being read (most recently listened first);
    /// 2. the next unread book of each series being read (a series with a reading or finished book,
    ///    most recent activity first; "next" = first unread after the furthest started book);
    /// then nothing else. Books already on the iPod are skipped; a book that doesn't fit is skipped and
    /// smaller later ones are still tried. Books with an unknown (zero) size are never planned.
    public static func fill(freeBytes: Int64, library: [ABSBook], progress: [String: ABSProgress],
                            onDevice: Set<String>, quality: AudioQuality,
                            reserveBytes: Int64 = 20_000_000) -> [ABSBook] {
        var budget = freeBytes - reserveBytes
        guard budget > 0 else { return [] }
        func lastUpdate(_ b: ABSBook) -> Int64 { progress[b.id]?.lastUpdate ?? 0 }
        func status(_ b: ABSBook) -> ReadStatus { Shelf.status(b, progress: progress) }

        let reading = library.filter { status($0) == .reading }
            .sorted { lastUpdate($0) > lastUpdate($1) }

        // Series being read, by most recent activity.
        var activity: [String: Int64] = [:]
        var seriesOrder: [String] = []
        for b in library where status(b) != .unread {
            guard let name = b.series.first?.name else { continue }
            if activity[name] == nil { seriesOrder.append(name) }
            activity[name] = max(activity[name] ?? .min, lastUpdate(b))
        }
        seriesOrder = seriesOrder.enumerated()
            .sorted { (activity[$0.element]!, -$0.offset) > (activity[$1.element]!, -$1.offset) }
            .map(\.element)
        let nextInSeries: [ABSBook] = seriesOrder.compactMap { name in
            let ordered = Shelf.sortedBySequence(library.filter { $0.series.first?.name == name }, series: name)
            let furthest = ordered.lastIndex { status($0) != .unread } ?? -1
            return ordered[(furthest + 1)...].first { status($0) == .unread }
        }

        var plan: [ABSBook] = []
        var chosen = Set<String>()
        for b in reading + nextInSeries where !onDevice.contains(b.id) && !chosen.contains(b.id) {
            let size = BookPreparer.estimatedBytes(b, quality: quality)
            guard size > 0, size <= budget else { continue }
            budget -= size
            plan.append(b)
            chosen.insert(b.id)
        }
        return plan
    }
}
