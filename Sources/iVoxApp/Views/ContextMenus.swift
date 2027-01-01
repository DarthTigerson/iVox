import AppKit
import IVoxCore
import SwiftUI

// Right-click menus. Every item mirrors something already reachable with a click elsewhere; removing a book
// always goes through the same confirmation dialog as the On iPod remove button (`AppModel.pendingRemoval`).

/// A book (shelf card, list row, hero cover, On iPod row).
struct BookContextMenu: View {
    @Environment(AppModel.self) private var model
    var bookId: String
    /// False on the On iPod page, where the "show" items would just point back at the same place.
    var showOnIPodLink = true

    var body: some View {
        let book = model.books.first { $0.id == bookId }
        let phase = model.installs[bookId]
        let onDevice = model.device?.contains(bookId) == true

        // iPod
        if let phase, phase.isActive {
            Button("Cancel Adding") { model.cancelInstall(bookId) }
                .disabled(phase == .copying)
        } else if onDevice {
            if showOnIPodLink {
                Button("Show on iPod") { model.selection = .onIPod }
            }
            Button("Remove from iPod…") { model.pendingRemoval = bookId }
                .disabled(model.syncing || model.driver == nil || model.removing.contains(bookId))
        } else if let book {
            let blocker = model.addBlocker(for: book)
            Button(phase.map { if case .failed = $0 { "Retry Adding to iPod" } else { "Add to iPod" } } ?? "Add to iPod") {
                model.add(book)
            }
            .disabled(blocker != nil)
        }

        if let book {
            let links = Self.links(for: book)
            if !links.isEmpty {
                Divider()
                ForEach(links, id: \.self) { detail in
                    Button("Go to \(detail.kindTitle) “\(model.title(for: detail))”") { model.openDetail(detail) }
                }
            }
        }

        if let url = model.webURL(item: bookId) {
            Divider()
            Button("Open in Audiobookshelf") { NSWorkspace.shared.open(url) }
            Button("Copy Link") { Pasteboard.copy(url.absoluteString) }
        }
    }

    /// Series, authors and narrators of a book, in that order, without duplicates.
    static func links(for book: ABSBook) -> [LibraryDetail] {
        var out: [LibraryDetail] = book.series.prefix(1).map { .series($0.name) }
        out += book.authorNames.map { .author($0) }
        out += book.narrators.map { .narrator($0) }
        var seen = Set<LibraryDetail>()
        return out.filter { seen.insert($0).inserted }
    }
}

/// A series, collection, author or narrator card or row.
struct GroupContextMenu: View {
    @Environment(AppModel.self) private var model
    var detail: LibraryDetail
    var books: [ABSBook]

    var body: some View {
        Button("Open") { model.openDetail(detail) }
        let addable = books.filter { model.addBlocker(for: $0) == nil }
        if model.device != nil {
            Button(addable.isEmpty ? "Add to iPod" : "Add \(GroupCard.countText(addable.count)) to iPod") {
                model.addAll(addable)
            }
            .disabled(addable.isEmpty || addable.map(model.estimatedSize).reduce(0, +) > (model.device.map { $0.freeBytes - model.reservedBytes } ?? 0))
            .help("Adds the books that aren't on the iPod yet, if they all fit")
        }
        if let url = model.webURL(detail: detail) {
            Divider()
            Button("Open in Audiobookshelf") { NSWorkspace.shared.open(url) }
        }
    }
}

enum Pasteboard {
    static func copy(_ string: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(string, forType: .string)
    }
}

extension AppModel {
    /// The Audiobookshelf web page for a book.
    func webURL(item id: String) -> URL? {
        serverConfig?.baseURL.appending(path: "item").appending(path: id)
    }

    /// The Audiobookshelf web page for a collection or author (series and narrators have no page we can address).
    func webURL(detail: LibraryDetail) -> URL? {
        guard let base = serverConfig?.baseURL else { return nil }
        switch detail {
        case .collection(let id): return base.appending(path: "collection").appending(path: id)
        case .author(let name):
            guard let author = authors.first(where: { $0.name == name }) else { return nil }
            return base.appending(path: "author").appending(path: author.id)
        case .series, .narrator: return nil
        }
    }
}
