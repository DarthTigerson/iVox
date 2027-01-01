import IVoxCore
import SwiftUI

// Author and narrator profiles: the round photo (authors with an ABS photo) or initials, and the header at the
// top of their Library page.

/// An author's ABS photo in a circle, or their initials while it loads / when they have none.
struct AuthorAvatar: View {
    @Environment(AppModel.self) private var model
    var name: String
    @ViewState private var image: NSImage?

    var body: some View {
        let author = model.absAuthor(named: name)
        let shown = image ?? author.flatMap { model.authorPhotos.cached($0.id) }
        Group {
            if let shown {
                Color.clear
                    .aspectRatio(1, contentMode: .fit)
                    .overlay { Image(nsImage: shown).resizable().scaledToFill() }
                    .clipShape(Circle())
                    .overlay(Circle().strokeBorder(.primary.opacity(0.1)))
            } else {
                InitialsAvatar(name: name)
            }
        }
        .task(id: author?.id) {
            guard !model.demoMode, let author, author.imagePath != nil else { return }
            image = await model.authorPhotos.image(for: author.id)
        }
        .accessibilityHidden(true)
    }
}

/// Round artwork for a person group: authors get their photo, narrators their initials.
struct PersonAvatar: View {
    var name: String
    var isAuthor: Bool

    var body: some View {
        if isAuthor { AuthorAvatar(name: name) } else { InitialsAvatar(name: name) }
    }
}

/// Top of an author or narrator page: big avatar, name, stats, bio (authors) or the authors they narrated.
struct ProfileHeader: View {
    @Environment(AppModel.self) private var model
    var name: String
    var isAuthor: Bool
    var books: [ABSBook]

    var body: some View {
        let stats = Browse.profileStats(books, progress: model.progress,
                                        onDevice: Set(model.device?.books.map(\.libraryItemId) ?? []))
        HStack(alignment: .top, spacing: 26) {
            PersonAvatar(name: name, isAuthor: isAuthor)
                .frame(width: 132)
                .shadow(color: .black.opacity(0.12), radius: 6, y: 3)
            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(isAuthor ? "Author" : "Narrator")
                        .font(.caption.weight(.semibold)).textCase(.uppercase).foregroundStyle(.secondary)
                    Text(name).font(.system(size: 34, weight: .regular, design: .serif)).lineLimit(2)
                }
                StatStrip(items: statItems(stats))
                if isAuthor {
                    if let bio = model.absAuthor(named: name)?.description { BioText(text: bio).padding(.top, 2) }
                } else {
                    narratedAuthors
                }
            }
            .padding(.top, 8)
            .frame(maxWidth: 640, alignment: .leading)
        }
        .padding(.top, 6)
    }

    private func statItems(_ s: ProfileStats) -> [StatStrip.Item] {
        var items: [StatStrip.Item] = [.init(value: "\(s.books)", label: s.books == 1 ? "book" : "books")]
        if isAuthor, !s.series.isEmpty { items.append(.init(value: "\(s.series.count)", label: "series")) }
        items.append(.init(value: Format.duration(s.duration), label: isAuthor ? "listening" : "narrated"))
        items.append(.init(value: "\(s.finished)", label: "finished"))
        if model.device != nil { items.append(.init(value: "\(s.onDevice)", label: "on iPod")) }
        return items
    }

    @ViewBuilder
    private var narratedAuthors: some View {
        let names = Browse.authors(narratedBy: name, in: model.books)
        if !names.isEmpty {
            VStack(alignment: .leading, spacing: 7) {
                Text("Authors they've narrated").font(.callout).foregroundStyle(.secondary)
                ChipFlow(spacing: 6) {
                    ForEach(names, id: \.self) { AuthorChip(name: $0) }
                }
            }
            .padding(.top, 4)
        }
    }
}

/// "12 books │ 3 series │ 48h 10m listening │ …": values over small labels, hairline dividers between.
struct StatStrip: View {
    struct Item: Hashable { var value: String; var label: String }
    var items: [Item]

    var body: some View {
        HStack(spacing: 16) {
            ForEach(Array(items.enumerated()), id: \.offset) { i, item in
                if i > 0 { Divider().frame(height: 26) }
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.value).font(.title3.weight(.semibold)).monospacedDigit()
                    Text(item.label).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .fixedSize()
        .accessibilityElement(children: .combine)
    }
}

/// A bio cut to three lines with a More / Less toggle (shown only when the text doesn't fit).
struct BioText: View {
    var text: String
    @ViewState private var expanded = false
    @ViewState private var fullHeight: CGFloat = 0
    @ViewState private var clippedHeight: CGFloat = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(text)
                .font(.body)
                .foregroundStyle(.secondary)
                .lineSpacing(2)
                .lineLimit(expanded ? nil : 3)
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGFloat.self, of: \.size.height) { if !expanded { clippedHeight = $0 } }
                .background(alignment: .topLeading) {
                    Text(text).font(.body).lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                        .hidden()
                        .onGeometryChange(for: CGFloat.self, of: \.size.height) { fullHeight = $0 }
                }
                .textSelection(.enabled)
            if expanded || fullHeight > clippedHeight + 1 {
                Button(expanded ? "Less" : "More") { withAnimation(.easeInOut(duration: 0.2)) { expanded.toggle() } }
                    .buttonStyle(.plain)
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(Theme.accentText)
            }
        }
    }
}

/// A small capsule with an author's avatar and name; opens their page.
struct AuthorChip: View {
    @Environment(AppModel.self) private var model
    var name: String

    var body: some View {
        Button { model.openDetail(.author(name)) } label: {
            HStack(spacing: 6) {
                AuthorAvatar(name: name).frame(width: 22)
                Text(name).font(.callout)
            }
            .padding(.leading, 3).padding(.trailing, 10).padding(.vertical, 3)
            .background(Capsule().fill(Color.accentColor.opacity(0.1)))
            .overlay(Capsule().strokeBorder(Color.accentColor.opacity(0.22)))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .help("Open \(name)")
    }
}

/// Wraps its subviews onto as many lines as needed (chips).
struct ChipFlow: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        return CGSize(width: rows.map(\.width).max() ?? 0,
                      height: rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(0, rows.count - 1)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(width: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for i in row.indices {
                let size = subviews[i].sizeThatFits(.unspecified)
                subviews[i].place(at: CGPoint(x: x, y: y + (row.height - size.height) / 2), proposal: .unspecified)
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row { var indices: [Int] = []; var width: CGFloat = 0; var height: CGFloat = 0 }

    private func arrange(width: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = [Row()]
        for i in subviews.indices {
            let size = subviews[i].sizeThatFits(.unspecified)
            let extra = rows[rows.count - 1].indices.isEmpty ? size.width : rows[rows.count - 1].width + spacing + size.width
            if extra > width, !rows[rows.count - 1].indices.isEmpty {
                rows.append(Row())
            }
            let row = rows.count - 1
            rows[row].width = rows[row].indices.isEmpty ? size.width : rows[row].width + spacing + size.width
            rows[row].height = max(rows[row].height, size.height)
            rows[row].indices.append(i)
        }
        return rows.filter { !$0.indices.isEmpty }
    }
}

/// "Series by this author": the author's series as stack cards in a horizontal row.
struct AuthorSeriesRow: View {
    @Environment(AppModel.self) private var model
    var series: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(series.count == 1 ? "Series" : "Series by this author").font(Theme.serif(.title2, .medium))
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 26) {
                    ForEach(series, id: \.self) { name in
                        SeriesStackCard(name: name, books: model.books(inSeries: name)).frame(width: 150)
                    }
                }
                .padding(.top, 10)   // room for the stacked edges above each cover
                .padding(.bottom, 6)
            }
            .scrollIndicators(.never)
        }
    }
}

/// Author names of a series header, each opening its author's page.
struct AuthorLinks: View {
    @Environment(AppModel.self) private var model
    var names: [String]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(names.enumerated()), id: \.offset) { i, name in
                if i > 0 { Text(", ") }
                Button(name) { model.openDetail(.author(name)) }
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.accentText)
                    .help("Open \(name)")
            }
        }
    }
}
