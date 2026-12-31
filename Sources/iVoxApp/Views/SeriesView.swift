import IVoxCore
import SwiftUI

/// One series, books in sequence order (#1 first), with the same read-status chips as the shelf.
struct SeriesView: View {
    @Environment(AppModel.self) private var model
    var name: String
    @Binding var filter: ReadFilter
    var layout: LibraryLayout
    var search: String

    var body: some View {
        let all = model.books(inSeries: name)
        let shown = all.filter { filter.matches(model.readStatus($0)) && LibraryView.matches($0, search: search) }
        let read = Shelf.finishedCount(all, progress: model.progress)
        VStack(alignment: .leading, spacing: 18) {
            Button { model.librarySeries = nil } label: {
                Label("Library", systemImage: "chevron.left").font(.callout.weight(.medium))
            }
            .buttonStyle(.borderless)
            .keyboardShortcut("[", modifiers: .command)
            .help("Back to the Library")

            HStack(alignment: .center, spacing: 20) {
                SeriesCoverFan(books: all).frame(width: 110)
                VStack(alignment: .leading, spacing: 6) {
                    Text("Series").font(.caption.weight(.semibold)).textCase(.uppercase).foregroundStyle(.secondary)
                    Text(name).font(.system(size: 28, weight: .regular, design: .serif))
                    Text("\(all.first?.author ?? "") · \(all.count) books · \(Format.duration(all.reduce(0) { $0 + $1.duration }))")
                        .font(.callout).foregroundStyle(.secondary)
                    HStack(spacing: 8) {
                        ProgressBar(fraction: Double(read) / Double(max(1, all.count)), fill: Theme.shuffleTeal, height: 5)
                            .frame(width: 140)
                        Text("\(read) of \(all.count) read").font(.callout).monospacedDigit()
                    }
                    .padding(.top, 4)
                }
            }

            ReadFilterChips(filter: $filter, books: all)

            if shown.isEmpty {
                Text(all.isEmpty ? "This series isn’t in the library any more." : "No books in this series match.")
                    .foregroundStyle(.secondary).padding(.vertical, 30).frame(maxWidth: .infinity)
            } else if layout == .grid {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 180, maximum: 240), spacing: 26, alignment: .top)],
                          alignment: .leading, spacing: 30) {
                    ForEach(shown) { BookCard(book: $0, sequenceLabel: $0.sequenceLabel(in: name)) }
                }
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(shown) { book in
                        BookRow(book: book, sequenceLabel: book.sequenceLabel(in: name))
                        Divider()
                    }
                }
            }
        }
    }
}
