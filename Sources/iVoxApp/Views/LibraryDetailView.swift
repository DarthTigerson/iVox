import IVoxCore
import SwiftUI

/// A series, collection, author or narrator page: header, then its books with the same read filter, sort and
/// grid/list as the shelf. "Library order" keeps the page's natural order (series: reading order).
struct LibraryDetailView: View {
    @Environment(AppModel.self) private var model
    var detail: LibraryDetail
    @Binding var filter: ReadFilter
    @Binding var sort: SortKey
    var layout: LibraryLayout
    var search: String

    var body: some View {
        let all = model.books(for: detail)
        let shown = Browse.sorted(all, by: sort, progress: model.progress)
            .filter { filter.matches(model.readStatus($0)) && LibraryView.matches($0, search: search) }
        VStack(alignment: .leading, spacing: 18) {
            switch detail {
            case .author(let name):
                ProfileHeader(name: name, isAuthor: true, books: all)
                let series = Browse.profileStats(all, progress: [:], onDevice: []).series
                if !series.isEmpty { AuthorSeriesRow(series: series).padding(.top, 10) }
            case .narrator(let name):
                ProfileHeader(name: name, isAuthor: false, books: all)
            case .series, .collection:
                header(all)
            }
            LibraryFilterBar(scope: nil, filter: $filter, sort: $sort, books: all, title: hasSections(all) ? "Books" : nil)
                .padding(.top, hasSections(all) ? 8 : 0)
            BookShelf(books: shown, layout: layout, series: seriesName,
                      emptyText: all.isEmpty ? "No books here any more." : "No books here match.")
        }
    }

    /// Author pages with a series row title their book grid.
    private func hasSections(_ all: [ABSBook]) -> Bool {
        detail.isAuthor && all.contains { !$0.series.isEmpty }
    }

    private var seriesName: String? { if case .series(let name) = detail { name } else { nil } }

    private func header(_ all: [ABSBook]) -> some View {
        let read = Shelf.finishedCount(all, progress: model.progress)
        return HStack(alignment: .center, spacing: 20) {
            Group {
                switch detail {
                case .series: StackedCover(books: all)
                case .collection: CoverMosaic(books: all)
                case .author(let name): AuthorAvatar(name: name)
                case .narrator(let name): InitialsAvatar(name: name)
                }
            }
            .frame(width: 104)
            .shadow(color: .black.opacity(0.15), radius: 4, y: 2)
            VStack(alignment: .leading, spacing: 6) {
                Text(detail.kindTitle).font(.caption.weight(.semibold)).textCase(.uppercase).foregroundStyle(.secondary)
                Text(model.title(for: detail)).font(.system(size: 28, weight: .regular, design: .serif))
                subtitle(all).font(.callout).foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    ProgressBar(fraction: Double(read) / Double(max(1, all.count)), fill: Theme.shuffleTeal, height: 5)
                        .frame(width: 140)
                    Text("\(read) of \(all.count) read").font(.callout).monospacedDigit()
                }
                .padding(.top, 4)
            }
        }
        .padding(.top, 6)
    }

    /// "Author · 3 books · 24h 10m"; on series pages the author names open their pages.
    private func subtitle(_ all: [ABSBook]) -> some View {
        let rest = [GroupCard.countText(all.count), Format.duration(all.reduce(0) { $0 + $1.duration })].joined(separator: " · ")
        return HStack(spacing: 0) {
            if case .series = detail, let authors = all.first?.authorNames, !authors.isEmpty {
                AuthorLinks(names: authors)
                Text(" · ")
            }
            Text(rest)
        }
    }
}
