import IVoxCore
import SwiftUI

/// The Library's filter bar: browse scope on the left (shelf only), read status and sort on the right.
struct LibraryFilterBar: View {
    /// Nil on detail pages, which have no scope picker.
    var scope: Binding<LibraryScope>?
    @Binding var filter: ReadFilter
    @Binding var sort: SortKey
    /// Books the read-status counts are taken from.
    var books: [ABSBook]
    /// Section title on the left (detail pages that have sections above their books).
    var title: String? = nil

    var body: some View {
        HStack(spacing: 10) {
            if let title { Text(title).font(Theme.serif(.title2, .medium)) }
            if let scope {
                Picker("Show", selection: scope) {
                    ForEach(LibraryScope.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                .help("Browse the library by")
            }
            Spacer(minLength: 8)
            ReadFilterMenu(filter: $filter, books: books)
            Menu {
                Picker("Sort by", selection: $sort) {
                    ForEach(SortKey.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.inline)
            } label: {
                Label(sort.title, systemImage: "arrow.up.arrow.down")
            }
            .fixedSize()
            .help("Sort by")
        }
    }
}

/// All · Reading · Unread · Finished, each with how many of `books` it matches.
struct ReadFilterMenu: View {
    @Environment(AppModel.self) private var model
    @Binding var filter: ReadFilter
    var books: [ABSBook]

    var body: some View {
        let statuses = books.map(model.readStatus)
        let counts = Dictionary(uniqueKeysWithValues: ReadFilter.allCases.map { f in (f, statuses.filter(f.matches).count) })
        Menu {
            Picker("Show", selection: $filter) {
                ForEach(ReadFilter.allCases, id: \.self) { f in
                    Text("\(f.title)  \(counts[f] ?? 0)").tag(f)
                }
            }
            .pickerStyle(.inline)
        } label: {
            Label("\(filter.title) · \(counts[filter] ?? 0)",
                  systemImage: filter == .all ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
        }
        .fixedSize()
        .help("Filter by read status")
    }
}

extension ReadFilter {
    var title: String {
        switch self {
        case .all: "All"
        case .reading: "Reading"
        case .unread: "Unread"
        case .finished: "Finished"
        }
    }
}

extension ShelfItem {
    var seriesName: String? { if case .series(let name, _) = self { name } else { nil } }
}
