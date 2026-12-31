import IVoxCore
import SwiftUI

/// Mockup B: "Continue listening" hero, then the shelf (grid or list) with search and sort.
struct LibraryView: View {
    @Environment(AppModel.self) private var model
    @ViewState private var search = ""
    @AppStorage("librarySort") private var sort: LibrarySort = .library
    @AppStorage("libraryLayout") private var layout: LibraryLayout = .grid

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
        .navigationTitle("Library")
        .searchable(text: $search, placement: .toolbar, prompt: "Search library")
        .toolbar {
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
        .safeAreaInset(edge: .bottom, spacing: 0) { LibraryStatusBar() }
    }

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                banners
                if search.isEmpty, let hero = model.continueListening {
                    ContinueListeningHero(book: hero)
                }
                shelfHeader
                if shelf.isEmpty {
                    Text("No books match “\(search)”.").foregroundStyle(.secondary).padding(.vertical, 30)
                        .frame(maxWidth: .infinity)
                } else if layout == .grid {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 180, maximum: 240), spacing: 26, alignment: .top)],
                              alignment: .leading, spacing: 30) {
                        ForEach(shelf) { BookCard(book: $0) }
                    }
                } else {
                    LazyVStack(spacing: 0) {
                        ForEach(shelf) { book in
                            BookRow(book: book)
                            Divider()
                        }
                    }
                }
            }
            .padding(.horizontal, 26)
            .padding(.vertical, 20)
        }
    }

    @ViewBuilder
    private var banners: some View {
        if case .unreachable(let message) = model.auth {
            Banner(symbol: "wifi.exclamationmark", tint: .orange, text: message,
                   action: ("Retry", { Task { await model.loadLibrary() } }))
        }
        if model.device == nil {
            Banner(symbol: "ipodshuffle.gen4", tint: .secondary,
                   text: model.deviceDisabled ? "iPod detection is turned off (IVOX_DISABLE_DEVICE)." : "Connect your iPod to add books.")
        }
    }

    private var shelfHeader: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(search.isEmpty ? "On the shelf" : "Results").font(.system(size: 22, weight: .regular, design: .serif))
            Text("\(shelf.count)").font(.callout).foregroundStyle(.secondary)
            Spacer()
            Menu {
                Picker("Sort", selection: $sort) {
                    ForEach(LibrarySort.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.inline)
            } label: {
                Label(sort.title, systemImage: "line.3.horizontal.decrease")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
        }
    }

    private var shelf: [ABSBook] {
        let q = search.trimmingCharacters(in: .whitespaces)
        let filtered = q.isEmpty ? model.books : model.books.filter {
            $0.title.localizedCaseInsensitiveContains(q) || $0.author.localizedCaseInsensitiveContains(q)
        }
        switch sort {
        case .library: return filtered
        case .title: return filtered.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        case .author: return filtered.sorted { $0.author.localizedStandardCompare($1.author) == .orderedAscending }
        case .length: return filtered.sorted { $0.duration < $1.duration }
        case .recent: return filtered.sorted {
            (model.progress[$0.id]?.lastUpdate ?? 0) > (model.progress[$1.id]?.lastUpdate ?? 0)
        }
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

enum LibrarySort: String, CaseIterable, Identifiable {
    case library, recent, title, author, length
    var id: String { rawValue }
    var title: String {
        switch self {
        case .library: "Library order"
        case .recent: "Recently listened"
        case .title: "Title"
        case .author: "Author"
        case .length: "Length"
        }
    }
}

enum LibraryLayout: String { case grid, list }
