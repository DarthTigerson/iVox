import IVoxCore
import SwiftUI

/// The Library: filter bar (scope · read status · sort), then the shelf for the scope. "All" is the home page
/// with the Continue-listening hero on top. Series / collection / author / narrator pages open in place.
struct LibraryView: View {
    @Environment(AppModel.self) private var model
    @ViewState private var search = ""
    @ViewState private var filterPinned = false
    @AppStorage("libraryScope") private var scope: LibraryScope = .all
    @AppStorage("librarySortKey") private var sort: SortKey = .library
    @AppStorage("libraryLayout") private var layout: LibraryLayout = .grid
    @AppStorage("libraryFilter") private var filter: ReadFilter = .all

    var body: some View {
        Group {
            if !model.isLoggedIn {
                notConnected
            } else if model.books.isEmpty {
                if model.loadingBooks {
                    ProgressView("Loading your library…").frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ContentUnavailableView("No books", systemImage: "books.vertical",
                                           description: Text("This library has no books yet."))
                }
            } else {
                content
            }
        }
        .navigationTitle(model.libraryDetail.map(model.title(for:)) ?? "Library")
        .searchable(text: $search, placement: .toolbar, prompt: model.libraryDetail == nil ? "Search \(scope == .all ? "library" : scope.title.lowercased())" : "Search")
        .toolbar {
            if model.libraryDetail != nil {
                ToolbarItem(placement: .navigation) {
                    Button { model.libraryDetail = nil } label: { Label("Library", systemImage: "chevron.left") }
                        .keyboardShortcut("[", modifiers: .command)
                        .help("Back to the Library")
                }
            }
            ToolbarItem {
                Picker("Layout", selection: $layout) {
                    Label("Grid", systemImage: "square.grid.2x2").tag(LibraryLayout.grid)
                    Label("List", systemImage: "list.bullet").tag(LibraryLayout.list)
                }
                .pickerStyle(.segmented)
                .help("Show as grid or list")
            }
            ToolbarItem {
                Button { Task { await model.loadLibrary() } } label: { Label("Reload", systemImage: "arrow.clockwise") }
                    .disabled(model.loadingBooks || !model.isLoggedIn)
                    .help("Reload books from Audiobookshelf")
            }
        }
    }

    private var content: some View {
        ScrollView {
            // A lazy stack so the filter bar can be a pinned section header: it sticks under the toolbar while
            // the shelf scrolls, so changing scope, filter or sort never needs a scroll back to the top.
            LazyVStack(alignment: .leading, spacing: 22, pinnedViews: .sectionHeaders) {
                banners.padding(.horizontal, 26)
                if let detail = model.libraryDetail {
                    LibraryDetailView(detail: detail, filter: $filter, sort: $sort, layout: layout, search: search)
                        .padding(.horizontal, 26)
                } else {
                    if scope == .all, search.isEmpty, filter == .all, case let heroBooks = model.heroBooks, !heroBooks.isEmpty {
                        ContinueListeningHero(books: heroBooks).padding(.horizontal, 26)
                    }
                    Section {
                        VStack(alignment: .leading, spacing: 22) { shelfContent }
                            .padding(.horizontal, 26)
                    } header: {
                        LibraryFilterBar(scope: $scope, filter: $filter, sort: $sort, books: countedBooks)
                            // Stuck to the top once it sits against the scroll view's edge.
                            .onGeometryChange(for: Bool.self) { $0.frame(in: .scrollView).minY < 12 } action: { filterPinned = $0 }
                            .padding(.horizontal, 26)
                            .padding(.vertical, 8)
                            .background {
                                if filterPinned {
                                    Rectangle().fill(.bar).overlay(alignment: .bottom) { Divider() }
                                }
                            }
                            .padding(.vertical, -8)
                    }
                }
            }
            .padding(.vertical, 20)
        }
    }

    // MARK: Shelf

    @ViewBuilder
    private var shelfContent: some View {
        switch scope {
        case .all: shelfItems
        case .books: BookShelf(books: filtered(sorted(searched)), layout: layout, emptyText: emptyText)
        case .series: GroupShelf(groups: groups(model.seriesGroups, natural: true), artwork: .stack, layout: layout,
                                 emptyText: emptyText) { .series($0.name) }
        case .collections: collectionShelf
        case .authors: GroupShelf(groups: groups(Browse.groups(model.books, by: .author), natural: true), artwork: .avatar,
                                  layout: layout, emptyText: emptyText) { .author($0.name) }
        case .narrators: GroupShelf(groups: groups(Browse.groups(model.books, by: .narrator), natural: true), artwork: .avatar,
                                    layout: layout, emptyText: model.books.contains { !$0.narrators.isEmpty } ? emptyText : "No narrators in this library.") { .narrator($0.name) }
        }
    }

    @ViewBuilder
    private var shelfItems: some View {
        let shelf = Shelf.items(sorted(searched), progress: model.progress, filter: filter)
        if shelf.isEmpty {
            EmptyShelf(text: emptyText)
        } else if layout == .grid {
            LazyVGrid(columns: ShelfGrid.columns, alignment: .leading, spacing: ShelfGrid.spacing) {
                ForEach(shelf) { item in
                    switch item {
                    case .single(let book): BookCard(book: book)
                    case .series(let name, let books): SeriesStackCard(name: name, books: books)
                    }
                }
            }
        } else {
            LazyVStack(spacing: 0) {
                ForEach(shelf) { item in
                    switch item {
                    case .single(let book): BookRow(book: book)
                    case .series(let name, let books): SeriesRow(name: name, books: books)
                    }
                    Divider()
                }
            }
        }
    }

    /// Collections, keyed by id (names can repeat).
    @ViewBuilder
    private var collectionShelf: some View {
        let all = model.collections.map { (id: $0.id, group: BookGroup(name: $0.name, books: Browse.books(in: $0, from: model.books))) }
        let rows = ordered(all, natural: true) { $0.group }
        if model.collections.isEmpty {
            EmptyShelf(text: "No collections in this library. Make them in Audiobookshelf.")
        } else if rows.isEmpty {
            EmptyShelf(text: emptyText)
        } else {
            GroupShelfLayout(layout: layout, ids: rows.map(\.id)) { i in
                let row = rows[i]
                if layout == .grid {
                    GroupCard(name: row.group.name, books: row.group.books, artwork: .mosaic, detail: .collection(row.id))
                } else {
                    GroupRow(name: row.group.name, books: row.group.books, artwork: .mosaic, detail: .collection(row.id))
                }
            }
        }
    }

    // MARK: Filtering

    static func matches(_ book: ABSBook, search: String) -> Bool {
        let q = search.trimmingCharacters(in: .whitespaces)
        return q.isEmpty || book.title.localizedCaseInsensitiveContains(q) || book.author.localizedCaseInsensitiveContains(q)
            || book.series.contains { $0.name.localizedCaseInsensitiveContains(q) }
            || book.narrators.contains { $0.localizedCaseInsensitiveContains(q) }
    }

    /// Books matching the search.
    private var searched: [ABSBook] { model.books.filter { Self.matches($0, search: search) } }

    /// Books the read-status menu counts: the searched books, or the books of the groups the search finds.
    private var countedBooks: [ABSBook] {
        let q = search.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return model.books }
        if scope == .all || scope == .books { return searched }
        let groups: [BookGroup] = switch scope {
        case .all, .books: []
        case .series: model.seriesGroups
        case .collections: model.collections.map { BookGroup(name: $0.name, books: Browse.books(in: $0, from: model.books)) }
        case .authors: Browse.groups(model.books, by: .author)
        case .narrators: Browse.groups(model.books, by: .narrator)
        }
        var seen = Set<String>()
        return groups.filter { matches($0) }.flatMap(\.books).filter { seen.insert($0.id).inserted }
    }

    private func filtered(_ books: [ABSBook]) -> [ABSBook] { books.filter { filter.matches(model.readStatus($0)) } }

    private func sorted(_ books: [ABSBook]) -> [ABSBook] { Browse.sorted(books, by: sort, progress: model.progress) }

    /// A group matches the search by its name or any of its books.
    private func matches(_ group: BookGroup) -> Bool {
        let q = search.trimmingCharacters(in: .whitespaces)
        return q.isEmpty || group.name.localizedCaseInsensitiveContains(q) || group.books.contains { Self.matches($0, search: q) }
    }

    /// Groups matching the search and the read filter (any of their books), ordered by the sort key:
    /// name order for Title/Author, their natural order for Library order, else by their best-placed book.
    private func groups(_ all: [BookGroup], natural: Bool) -> [BookGroup] { ordered(all, natural: natural) { $0 } }

    private func ordered<T>(_ all: [T], natural: Bool, group: (T) -> BookGroup) -> [T] {
        let shown = all.filter { item in
            let g = group(item)
            return matches(g) && (filter == .all || g.books.contains { filter.matches(model.readStatus($0)) })
        }
        switch sort {
        case .library where natural: return shown
        case .library, .title, .author:
            return shown.sorted { group($0).name.localizedStandardCompare(group($1).name) == .orderedAscending }
        default:
            let rank = Dictionary(sorted(model.books).enumerated().map { ($1.id, $0) }, uniquingKeysWith: { a, _ in a })
            func best(_ item: T) -> Int { group(item).books.compactMap { rank[$0.id] }.min() ?? .max }
            return shown.enumerated().sorted { (best($0.element), $0.offset) < (best($1.element), $1.offset) }.map(\.element)
        }
    }

    private var emptyText: String {
        if !search.isEmpty { return "Nothing matches “\(search)”." }
        return "No \(filter.title.lowercased()) books."
    }

    // MARK: Other states

    @ViewBuilder
    private var banners: some View {
        if case .unreachable(let message) = model.auth {
            Banner(symbol: "wifi.exclamationmark", tint: .orange, text: message,
                   action: ("Retry", { Task { await model.loadLibrary() } }))
        }
    }

    private var notConnected: some View {
        let message: String = if case .needsSignIn(let m) = model.auth { m } else { "Connect to your Audiobookshelf server to see your books." }
        return ContentUnavailableView {
            Label("Not connected", systemImage: "server.rack")
        } description: {
            Text(message)
        } actions: {
            Button("Open Server Settings") { model.selection = .server }.buttonStyle(.borderedProminent)
        }
    }
}

enum LibraryLayout: String { case grid, list }

/// Shared grid metrics so every shelf card is the same size.
enum ShelfGrid {
    static let columns = [GridItem(.adaptive(minimum: 180, maximum: 240), spacing: 26, alignment: .top)]
    static let spacing: CGFloat = 34
}

struct EmptyShelf: View {
    var text: String
    var body: some View {
        Text(text).foregroundStyle(.secondary).padding(.vertical, 30).frame(maxWidth: .infinity)
    }
}

/// Books as cards or rows, no stacking. `series` adds "#3" labels.
struct BookShelf: View {
    var books: [ABSBook]
    var layout: LibraryLayout
    var series: String?
    var emptyText: String

    var body: some View {
        if books.isEmpty {
            EmptyShelf(text: emptyText)
        } else if layout == .grid {
            LazyVGrid(columns: ShelfGrid.columns, alignment: .leading, spacing: ShelfGrid.spacing) {
                ForEach(books) { BookCard(book: $0, sequenceLabel: series.flatMap($0.sequenceLabel(in:))) }
            }
        } else {
            LazyVStack(spacing: 0) {
                ForEach(books) { book in
                    BookRow(book: book, sequenceLabel: series.flatMap(book.sequenceLabel(in:)))
                    Divider()
                }
            }
        }
    }
}

/// Series / author / narrator groups as cards or rows.
struct GroupShelf: View {
    var groups: [BookGroup]
    var artwork: GroupArtwork
    var layout: LibraryLayout
    var emptyText: String
    var detail: (BookGroup) -> LibraryDetail

    var body: some View {
        if groups.isEmpty {
            EmptyShelf(text: emptyText)
        } else {
            GroupShelfLayout(layout: layout, ids: groups.map(\.id)) { i in
                let g = groups[i]
                if layout == .grid {
                    GroupCard(name: g.name, books: g.books, artwork: artwork, detail: detail(g))
                } else {
                    GroupRow(name: g.name, books: g.books, artwork: artwork, detail: detail(g))
                }
            }
        }
    }
}

/// Grid or divided list of `ids.count` items.
struct GroupShelfLayout<Item: View>: View {
    var layout: LibraryLayout
    var ids: [String]
    @ViewBuilder var item: (Int) -> Item

    var body: some View {
        let indexed = Array(ids.enumerated())
        if layout == .grid {
            LazyVGrid(columns: ShelfGrid.columns, alignment: .leading, spacing: ShelfGrid.spacing) {
                ForEach(indexed, id: \.element) { i, _ in item(i) }
            }
        } else {
            LazyVStack(spacing: 0) {
                ForEach(indexed, id: \.element) { i, _ in
                    item(i)
                    Divider()
                }
            }
        }
    }
}
