import IVoxCore
import SwiftUI

/// Shelf grid item: cover with progress badge, serif title, author · length, add button + size.
struct BookCard: View {
    @Environment(AppModel.self) private var model
    var book: ABSBook
    /// "#3" on series pages.
    var sequenceLabel: String?
    /// Re-renders sizes when Settings › Audio for iPod changes.
    @AppStorage(AppSettings.Keys.audioQuality) private var audioQuality = AppSettings.AudioQuality.original.rawValue

    var body: some View {
        let finished = model.readStatus(book) == .finished
        VStack(alignment: .leading, spacing: 6) {
            CoverImage(bookId: book.id, title: book.title, author: book.author)
                .opacity(finished ? 0.62 : 1)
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
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                if let sequenceLabel {
                    Text(sequenceLabel).font(.callout.weight(.semibold)).foregroundStyle(Theme.accent).monospacedDigit()
                }
                Text(book.title)
                    .font(Theme.serif(.title3, .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(finished ? .secondary : .primary)
            Text("\(book.author) · \(Format.duration(book.duration))")
                .font(.callout)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            HStack {
                AddToIPodButton(book: book)
                Spacer(minLength: 4)
                Text(Format.bytes(model.estimatedSize(book)))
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
        // Reading keeps the progress ring; finished books get the ribbon instead.
        if model.readStatus(book) == .finished {
            // Bottom-corner badge (a top ribbon covered cover titles).
            Label("Finished", systemImage: "checkmark")
                .labelStyle(.titleAndIcon)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(Theme.shuffleTeal.opacity(0.9), in: Capsule())
                .accessibilityLabel("Finished")
        } else if let p = model.progress[book.id], !p.isFinished, model.readStatus(book) == .reading {
            HStack(spacing: 4) {
                ProgressRing(fraction: p.progress).frame(width: 11, height: 11)
                Text("\(Int((p.progress * 100).rounded()))%")
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(.black.opacity(0.6), in: Capsule())
        }
    }
}

/// Check-mark ribbon hanging from the top corner of a finished book's cover.
struct FinishedRibbon: View {
    var width: CGFloat = 26

    var body: some View {
        Image(systemName: "checkmark")
            .font(.system(size: width * 0.46, weight: .heavy))
            .foregroundStyle(.white)
            .padding(.bottom, width * 0.32)
            .frame(width: width, height: width * 1.45)
            .background(RibbonShape().fill(Theme.shuffleTeal.gradient))
            .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
            .padding(.leading, width * 0.4)
            .help("Finished")
            .accessibilityLabel("Finished")
    }
}

/// A bookmark ribbon: rectangle with a notch cut into the bottom edge.
struct RibbonShape: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.midX, y: r.maxY - r.width * 0.32))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}
