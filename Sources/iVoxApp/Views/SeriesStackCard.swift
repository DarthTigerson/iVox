import IVoxCore
import SwiftUI

/// A series on the shelf: covers fanned like a stack, "×N", series name, "k of N read". Opens the series page.
struct SeriesStackCard: View {
    @Environment(AppModel.self) private var model
    var name: String
    var books: [ABSBook]

    var body: some View {
        let read = Shelf.finishedCount(books, progress: model.progress)
        Button { model.openSeries(name) } label: {
            VStack(alignment: .leading, spacing: 6) {
                SeriesCoverFan(books: books)
                    .overlay(alignment: .topTrailing) { countBadge.padding(8) }
                    .padding(.bottom, 4)
                Text(name)
                    .font(Theme.serif(.title3, .medium))
                    .lineLimit(1)
                Text("\(authors) · \(books.count) books")
                    .font(.callout).foregroundStyle(.secondary).lineLimit(1)
                HStack(spacing: 8) {
                    ProgressBar(fraction: Double(read) / Double(max(1, books.count)), fill: Theme.shuffleTeal, height: 4)
                        .frame(maxWidth: 80)
                    Text("\(read) of \(books.count) read").font(.caption).foregroundStyle(.secondary).monospacedDigit()
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                }
                .padding(.top, 4)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Open the \(name) series")
        .accessibilityLabel("\(name), series of \(books.count) books, \(read) read")
    }

    private var countBadge: some View {
        Text("×\(books.count)")
            .font(.caption.weight(.bold)).monospacedDigit()
            .foregroundStyle(.white)
            .padding(.horizontal, 7).padding(.vertical, 3)
            .background(.black.opacity(0.6), in: Capsule())
    }

    private var authors: String {
        var seen: [String] = []
        for b in books where !seen.contains(b.author) { seen.append(b.author) }
        return seen.count > 1 ? "\(seen[0]) & others" : seen.first ?? ""
    }
}

/// Up to three covers fanned behind each other; the front one is the book to read next.
struct SeriesCoverFan: View {
    var books: [ABSBook]
    var cornerRadius: CGFloat = 6
    @Environment(AppModel.self) private var model

    var body: some View {
        let front = books.firstIndex { model.readStatus($0) != .finished } ?? 0
        let order = Array((books[front...] + books[..<front]).prefix(3))
        GeometryReader { geo in
            let w = geo.size.width * 0.8
            ZStack {
                ForEach(Array(order.enumerated().reversed()), id: \.element.id) { i, b in
                    CoverImage(bookId: b.id, title: b.title, author: b.author, cornerRadius: cornerRadius)
                        .frame(width: w)
                        .brightness(i == 0 ? 0 : -0.08 * Double(i))
                        .shadow(color: .black.opacity(i == 0 ? 0.22 : 0.15), radius: 4, y: 2)
                        .rotationEffect(.degrees(Double(i) * 5), anchor: .bottomLeading)
                        .offset(x: CGFloat(i) * geo.size.width * 0.045, y: -CGFloat(i) * geo.size.width * 0.015)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .bottomLeading)
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

/// List-mode row for a series: small fanned covers, name, "×N · k of N read", chevron.
struct SeriesRow: View {
    @Environment(AppModel.self) private var model
    var name: String
    var books: [ABSBook]

    var body: some View {
        let read = Shelf.finishedCount(books, progress: model.progress)
        Button { model.openSeries(name) } label: {
            HStack(spacing: 14) {
                SeriesCoverFan(books: books, cornerRadius: 4).frame(width: 52)
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).font(.body.weight(.semibold)).lineLimit(1)
                    Text("Series · \(books.first?.author ?? "")").font(.callout).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                Text("×\(books.count)").font(.callout.weight(.semibold)).monospacedDigit()
                Text("\(read) of \(books.count) read").font(.callout).foregroundStyle(.secondary).monospacedDigit()
                    .frame(width: 100, alignment: .trailing)
                Image(systemName: "chevron.right").foregroundStyle(.tertiary).frame(width: 150, alignment: .trailing)
            }
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Open the \(name) series")
    }
}
