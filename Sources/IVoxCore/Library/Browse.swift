import Foundation

/// A named group of books (an author or narrator) for the browse scopes.
public struct BookGroup: Sendable, Equatable, Identifiable {
    public var name: String
    public var books: [ABSBook]
    public var id: String { name }
    public init(name: String, books: [ABSBook]) { self.name = name; self.books = books }
}

public enum GroupKey: Sendable { case author, narrator }

public enum SortKey: String, Sendable, CaseIterable, Identifiable {
    case library, recentlyAdded, recentlyListened, title, author, length, published
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .library: "Library order"
        case .recentlyAdded: "Recently added"
        case .recentlyListened: "Recently listened"
        case .title: "Title"
        case .author: "Author"
        case .length: "Length"
        case .published: "Year published"
        }
    }
}

/// Numbers for an author or narrator profile header.
public struct ProfileStats: Sendable, Equatable {
    public var books: Int
    /// Distinct series (first series of each book), in book order.
    public var series: [String]
    /// Total listening length, seconds.
    public var duration: Double
    public var finished: Int
    public var onDevice: Int

    public init(books: Int, series: [String], duration: Double, finished: Int, onDevice: Int) {
        self.books = books; self.series = series; self.duration = duration; self.finished = finished; self.onDevice = onDevice
    }
}

public enum Browse {
    /// The ABS author whose name matches `name` (case-insensitive, surrounding spaces ignored).
    public static func author(named name: String, in authors: [ABSAuthor]) -> ABSAuthor? {
        let key = name.trimmingCharacters(in: .whitespaces)
        return authors.first { $0.name.trimmingCharacters(in: .whitespaces).caseInsensitiveCompare(key) == .orderedSame }
    }

    /// Book, series, length, finished and on-device counts for a group's books.
    public static func profileStats(_ books: [ABSBook], progress: [String: ABSProgress], onDevice: Set<String>) -> ProfileStats {
        var series: [String] = []
        for b in books { if let s = b.series.first?.name, !series.contains(s) { series.append(s) } }
        return ProfileStats(books: books.count, series: series, duration: books.reduce(0) { $0 + $1.duration },
                            finished: Shelf.finishedCount(books, progress: progress),
                            onDevice: books.filter { onDevice.contains($0.id) }.count)
    }

    /// Authors of the books `narrator` read: most books first, then by name (names merged case-insensitively).
    public static func authors(narratedBy narrator: String, in books: [ABSBook]) -> [String] {
        let narrated = books.filter { $0.narrators.contains { $0.caseInsensitiveCompare(narrator) == .orderedSame } }
        return groups(narrated, by: .author)
            .enumerated()
            .sorted { ($1.element.books.count, $0.offset) < ($0.element.books.count, $1.offset) }
            .map(\.element.name)
    }

    /// Groups books by author or narrator. Names merge case-insensitively (first spelling with a capital wins);
    /// groups are sorted by name, books keep their input order.
    public static func groups(_ books: [ABSBook], by key: GroupKey) -> [BookGroup] {
        var order: [String] = []
        var names: [String: String] = [:]
        var members: [String: [ABSBook]] = [:]
        for book in books {
            let list = key == .author ? book.authorNames : book.narrators
            var seen = Set<String>()
            for name in list {
                let k = name.lowercased()
                guard seen.insert(k).inserted else { continue }
                if members[k] == nil { order.append(k); names[k] = name }
                else if let existing = names[k], existing == existing.lowercased(), name != name.lowercased() { names[k] = name }
                members[k, default: []].append(book)
            }
        }
        return order.map { BookGroup(name: names[$0]!, books: members[$0]!) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// The collection's books in collection order; ids not in `books` are skipped.
    public static func books(in collection: ABSCollection, from books: [ABSBook]) -> [ABSBook] {
        let byId = Dictionary(books.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        return collection.bookIds.compactMap { byId[$0] }
    }

    public static func sorted(_ books: [ABSBook], by key: SortKey, progress: [String: ABSProgress]) -> [ABSBook] {
        func byTitle(_ a: ABSBook, _ b: ABSBook) -> Bool { a.title.localizedStandardCompare(b.title) == .orderedAscending }
        switch key {
        case .library: return books
        case .title: return books.sorted(by: byTitle)
        case .author: return books.sorted {
            let r = $0.author.localizedStandardCompare($1.author)
            return r == .orderedSame ? byTitle($0, $1) : r == .orderedAscending
        }
        case .length: return books.sorted { $0.duration < $1.duration }
        case .recentlyAdded: return books.sorted { ($0.addedAt ?? .distantPast) > ($1.addedAt ?? .distantPast) }
        case .recentlyListened: return books.sorted {
            (progress[$0.id]?.lastUpdate ?? 0) > (progress[$1.id]?.lastUpdate ?? 0)
        }
        case .published: return books.sorted { ($0.publishedYear ?? .max) < ($1.publishedYear ?? .max) }
        }
    }
}
