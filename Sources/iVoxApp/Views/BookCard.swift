import IVoxCore
import SwiftUI

/// Shelf grid item: cover with progress badge, serif title, author · length, add button + size.
struct BookCard: View {
    @Environment(AppModel.self) private var model
    var book: ABSBook

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            CoverImage(bookId: book.id, title: book.title, author: book.author)
                .shadow(color: .black.opacity(0.18), radius: 4, y: 2)
                .overlay(alignment: .bottomLeading) { badge.padding(8) }
                .overlay(alignment: .topTrailing) {
                    if model.device?.contains(book.id) == true {
                        Image(systemName: "ipodshuffle.gen4")
                            .font(.caption.weight(.semibold))
                            .padding(5)
                            .background(.thinMaterial, in: Circle())
                            .padding(7)
                            .help("On your iPod")
                    }
                }
                .padding(.bottom, 4)
            Text(book.title)
                .font(Theme.serif(.title3, .medium))
                .lineLimit(1)
            Text("\(book.author) · \(Format.duration(book.duration))")
                .font(.callout)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            HStack {
                AddToIPodButton(book: book)
                Spacer(minLength: 4)
                Text(Format.bytes(book.sizeBytes))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            .padding(.top, 2)
            if case .tooBig = model.addBlocker(for: book), let reason = model.addBlocker(for: book)?.reason {
                Text(reason).font(.caption2).foregroundStyle(.orange).lineLimit(2)
            }
        }
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private var badge: some View {
        if let p = model.progress[book.id], p.progress > 0 {
            HStack(spacing: 4) {
                if p.isFinished {
                    Image(systemName: "checkmark.circle.fill")
                    Text("Finished")
                } else {
                    ProgressRing(fraction: p.progress).frame(width: 11, height: 11)
                    Text("\(Int((p.progress * 100).rounded()))%")
                }
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(.black.opacity(0.6), in: Capsule())
        }
    }
}

/// Tiny circular progress indicator for cover badges.
struct ProgressRing: View {
    var fraction: Double
    var body: some View {
        ZStack {
            Circle().stroke(.white.opacity(0.3), lineWidth: 2)
            Circle().trim(from: 0, to: fraction).stroke(.white, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
    }
}
