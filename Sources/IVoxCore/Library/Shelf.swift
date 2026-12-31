import Foundation

/// Where a book stands for the user. Finished = ABS `isFinished`; Reading = some progress, not finished;
/// Unread = no progress at all.
public enum ReadStatus: String, Sendable, CaseIterable {
    case unread, reading, finished
}

/// Library filter chips: All · Reading · Unread · Finished.
public enum ReadFilter: String, Sendable, CaseIterable {
    case all, reading, unread, finished

    public func matches(_ status: ReadStatus) -> Bool {
        switch self {
        case .all: true
        case .reading: status == .reading
        case .unread: status == .unread
        case .finished: status == .finished
        }
    }
}

/// One card on the library shelf: a standalone book, or a series stack (books in sequence order).
public enum ShelfItem: Sendable, Equatable, Identifiable {
    case single(ABSBook)
    case series(name: String, books: [ABSBook])

    /// Book id for singles, `"series:<name>"` for stacks.
    public var id: String {
        switch self {
        case .single(let b): b.id
        case .series(let name, _): "series:\(name)"
        }
    }

    /// Every book on this card (one for a single).
    public var books: [ABSBook] {
        switch self {
        case .single(let b): [b]
        case .series(_, let books): books
        }
    }
}

public enum Shelf {
    public static func status(_ book: ABSBook, progress: [String: ABSProgress]) -> ReadStatus {
        guard let p = progress[book.id] else { return .unread }
        if p.isFinished { return .finished }
        return (p.progress > 0 || p.currentTime > 0) ? .reading : .unread
    }

    /// Books of `series` in reading order: numeric sequence ascending (ties and unnumbered by title),
    /// books without a (numeric) sequence after the numbered ones, by title.
    public static func sortedBySequence(_ books: [ABSBook], series: String) -> [ABSBook] {
        func number(_ b: ABSBook) -> Double? {
            b.series.first { $0.name == series }?.sequence.flatMap { Double($0) }
        }
        return books.sorted { a, b in
            switch (number(a), number(b)) {
            case let (x?, y?) where x != y: return x < y
            case (.some, nil): return true
            case (nil, .some): return false
            default: return a.title.localizedStandardCompare(b.title) == .orderedAscending
            }
        }
    }

    /// The shelf: books grouped under their first series. A series with only one book in `books` stays a
    /// single card. Cards keep library order (a stack sits where its first book is). A stack matches the
    /// filter if any of its books do, and then keeps all of its books (so "k of N read" stays right).
    public static func items(_ books: [ABSBook], progress: [String: ABSProgress], filter: ReadFilter) -> [ShelfItem] {
        var order: [String] = []                // first-seen key per card
        var groups: [String: [ABSBook]] = [:]
        for b in books {
            let key = b.series.first.map { "series:\($0.name)" } ?? "book:\(b.id)"
            if groups[key] == nil { order.append(key) }
            groups[key, default: []].append(b)
        }
        return order.compactMap { key in
            let group = groups[key]!
            let item: ShelfItem
            if let name = group[0].series.first?.name, group.count > 1 {
                item = .series(name: name, books: sortedBySequence(group, series: name))
            } else {
                item = .single(group[0])
            }
            let keep = item.books.contains { filter.matches(status($0, progress: progress)) }
            return keep ? item : nil
        }
    }

    public static func finishedCount(_ books: [ABSBook], progress: [String: ABSProgress]) -> Int {
        books.filter { status($0, progress: progress) == .finished }.count
    }
}
