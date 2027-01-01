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

public enum Browse {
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
