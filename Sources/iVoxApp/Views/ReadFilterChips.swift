import IVoxCore
import SwiftUI

/// All · Reading · Unread · Finished, each with how many of `books` it matches.
struct ReadFilterChips: View {
    @Environment(AppModel.self) private var model
    @Binding var filter: ReadFilter
    var books: [ABSBook]

    var body: some View {
        let statuses = books.map(model.readStatus)
        HStack(spacing: 8) {
            ForEach(ReadFilter.allCases, id: \.self) { f in
                let count = statuses.filter(f.matches).count
                let selected = f == filter
                Button { filter = f } label: {
                    HStack(spacing: 5) {
                        Text(f.title)
                        Text("\(count)").foregroundStyle(selected ? Color.white.opacity(0.8) : .secondary).monospacedDigit()
                    }
                    .font(.callout.weight(.medium))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(selected ? Theme.accent : Color.primary.opacity(0.06)))
                    .foregroundStyle(selected ? Color.white : .primary)
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .help("Show \(f == .all ? "all books" : "\(f.title.lowercased()) books")")
            }
        }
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
