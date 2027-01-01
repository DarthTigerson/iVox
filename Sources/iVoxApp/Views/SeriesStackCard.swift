import IVoxCore
import SwiftUI

// One card family for the shelf: books, series, collections, authors and narrators all use a square
// artwork of the same size and the same caption (title line + secondary line).

/// Title line + secondary line under every shelf card.
struct CardCaption: View {
    var title: String
    var secondary: String
    /// "#3" on series pages.
    var sequenceLabel: String?
    var dimmed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                if let sequenceLabel {
                    Text(sequenceLabel).font(.callout.weight(.semibold)).foregroundStyle(Theme.accentText).monospacedDigit()
                }
                Text(title).font(Theme.serif(.title3, .medium)).lineLimit(1)
            }
            .foregroundStyle(dimmed ? .secondary : .primary)
            Text(secondary).font(.callout).foregroundStyle(.secondary).lineLimit(1)
        }
    }
}

/// The front book's cover with two thin "stacked edge" layers peeking out above it.
struct StackedCover: View {
    var books: [ABSBook]
    var cornerRadius: CGFloat = 6
    @Environment(AppModel.self) private var model

    var body: some View {
        let front = books.first { model.readStatus($0) != .finished } ?? books.first
        let edge = cornerRadius * 0.9
        ZStack {
            if let front {
                CoverImage(bookId: front.id, title: front.title, author: front.author, cornerRadius: cornerRadius)
            } else {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).fill(.quaternary).aspectRatio(1, contentMode: .fit)
            }
        }
        .background(alignment: .top) {
            GeometryReader { geo in
                let w = geo.size.width
                ZStack(alignment: .top) {
                    UnevenRoundedRectangle(topLeadingRadius: edge, topTrailingRadius: edge, style: .continuous)
                        .fill(Color.primary.opacity(0.13))
                        .frame(width: w * 0.84, height: 24).offset(y: -w * 0.07)
                    UnevenRoundedRectangle(topLeadingRadius: edge, topTrailingRadius: edge, style: .continuous)
                        .fill(Color.primary.opacity(0.24))
                        .frame(width: w * 0.92, height: 24).offset(y: -w * 0.035)
                }
                .frame(width: w, alignment: .top)
            }
        }
    }
}

/// 2×2 mosaic of the first four covers (a collection's artwork).
struct CoverMosaic: View {
    var books: [ABSBook]
    var cornerRadius: CGFloat = 6

    var body: some View {
        let shown = Array(books.prefix(4))
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                Grid(horizontalSpacing: 2, verticalSpacing: 2) {
                    ForEach(0..<2, id: \.self) { row in
                        GridRow {
                            ForEach(0..<2, id: \.self) { col in
                                let i = row * 2 + col
                                if i < shown.count {
                                    CoverImage(bookId: shown[i].id, title: shown[i].title, author: shown[i].author, cornerRadius: 0)
                                } else {
                                    Rectangle().fill(.quaternary).aspectRatio(1, contentMode: .fit)
                                }
                            }
                        }
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).strokeBorder(.primary.opacity(0.08)))
    }
}

/// Circular initials in an accent tint (author / narrator artwork).
struct InitialsAvatar: View {
    var name: String

    var body: some View {
        GeometryReader { geo in
            Circle()
                .fill(Color.accentColor.opacity(0.16))
                .overlay(Circle().strokeBorder(Color.accentColor.opacity(0.25)))
                .overlay {
                    Text(Self.initials(name))
                        .font(.system(size: geo.size.width * 0.3, weight: .medium, design: .serif))
                        .foregroundStyle(Theme.accentText)
                }
        }
        .aspectRatio(1, contentMode: .fit)
    }

    static func initials(_ name: String) -> String {
        let words = name.split(whereSeparator: { $0 == " " || $0 == "." || $0 == "-" }).filter { $0.first?.isLetter == true }
        let letters = (words.count > 1 ? [words.first!, words.last!] : Array(words.prefix(1))).compactMap(\.first)
        return letters.isEmpty ? "?" : String(letters).uppercased()
    }
}

/// What a group card shows as its artwork.
enum GroupArtwork {
    case stack, mosaic, avatar
}

/// A series, collection, author or narrator on the shelf. Opens its page.
struct GroupCard: View {
    @Environment(AppModel.self) private var model
    var name: String
    var books: [ABSBook]
    var artwork: GroupArtwork
    var detail: LibraryDetail

    var body: some View {
        Button { model.openDetail(detail) } label: {
            VStack(alignment: .leading, spacing: 6) {
                art
                    .shadow(color: .black.opacity(artwork == .avatar ? 0 : 0.18), radius: 4, y: 2)
                    .padding(.bottom, 4)
                CardCaption(title: name, secondary: GroupCard.countText(books.count))
                if artwork == .stack { readRow.padding(.top, 2) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu { GroupContextMenu(detail: detail, books: books) }
        .help("Open \(name)")
        .accessibilityLabel("\(detail.kindTitle) \(name), \(GroupCard.countText(books.count))")
    }

    @ViewBuilder
    private var art: some View {
        switch artwork {
        case .stack: StackedCover(books: books)
        case .mosaic: CoverMosaic(books: books)
        case .avatar: PersonAvatar(name: name, isAuthor: detail.isAuthor).padding(20)
        }
    }

    private var readRow: some View {
        let read = Shelf.finishedCount(books, progress: model.progress)
        return HStack(spacing: 8) {
            ProgressBar(fraction: Double(read) / Double(max(1, books.count)), fill: Theme.shuffleTeal, height: 4)
                .frame(maxWidth: 80)
            Text("\(read) of \(books.count) read").font(.caption).foregroundStyle(.secondary).monospacedDigit()
            Spacer(minLength: 0)
        }
        .frame(height: 22)
    }

    static func countText(_ n: Int) -> String { n == 1 ? "1 book" : "\(n) books" }
}

/// A series on the All shelf.
struct SeriesStackCard: View {
    var name: String
    var books: [ABSBook]

    var body: some View {
        GroupCard(name: name, books: books, artwork: .stack, detail: .series(name))
    }
}

/// List-mode row for a group: small artwork, name, "N books", chevron.
struct GroupRow: View {
    @Environment(AppModel.self) private var model
    var name: String
    var books: [ABSBook]
    var artwork: GroupArtwork
    var detail: LibraryDetail

    var body: some View {
        Button { model.openDetail(detail) } label: {
            HStack(spacing: 14) {
                Group {
                    switch artwork {
                    case .stack: StackedCover(books: books, cornerRadius: 4)
                    case .mosaic: CoverMosaic(books: books, cornerRadius: 4)
                    case .avatar: PersonAvatar(name: name, isAuthor: detail.isAuthor)
                    }
                }
                .frame(width: 48)
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).font(.body.weight(.semibold)).lineLimit(1)
                    Text("\(detail.kindTitle) · \(GroupCard.countText(books.count))").font(.callout).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                if artwork == .stack {
                    let read = Shelf.finishedCount(books, progress: model.progress)
                    Text("\(read) of \(books.count) read").font(.callout).foregroundStyle(.secondary).monospacedDigit()
                }
                Image(systemName: "chevron.right").foregroundStyle(.tertiary).frame(width: 40, alignment: .trailing)
            }
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu { GroupContextMenu(detail: detail, books: books) }
        .help("Open \(name)")
    }
}

/// List-mode row for a series on the All shelf.
struct SeriesRow: View {
    var name: String
    var books: [ABSBook]

    var body: some View {
        GroupRow(name: name, books: books, artwork: .stack, detail: .series(name))
    }
}
