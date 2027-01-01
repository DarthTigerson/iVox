import IVoxCore
import SwiftUI

/// List-mode library row: small cover, title/author, progress, size, add button.
struct BookRow: View {
    @Environment(AppModel.self) private var model
    var book: ABSBook
    /// "#3" on series pages.
    var sequenceLabel: String?
    /// Re-renders sizes when Settings › Audio for iPod changes.
    @AppStorage(AppSettings.Keys.audioQuality) private var audioQuality = AppSettings.AudioQuality.original.rawValue

    var body: some View {
        let finished = model.readStatus(book) == .finished
        HStack(spacing: 14) {
            CoverImage(bookId: book.id, title: book.title, author: book.author, cornerRadius: 4)
                .opacity(finished ? 0.62 : 1)
                .overlay(alignment: .topLeading) { if finished { FinishedRibbon(width: 13).offset(x: -3) } }
                .frame(width: 48)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    if let sequenceLabel { Text(sequenceLabel).foregroundStyle(Theme.accentText).monospacedDigit() }
                    Text(book.title).foregroundStyle(finished ? .secondary : .primary)
                }
                .font(.body.weight(.semibold)).lineLimit(1)
                Text("\(book.author) · \(Format.duration(book.duration))")
                    .font(.callout).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            Group {
                if finished {
                    Label("Finished", systemImage: "checkmark").foregroundStyle(Theme.shuffleTeal)
                } else if let p = model.progress[book.id], model.readStatus(book) == .reading {
                    HStack(spacing: 5) {
                        ProgressRing(fraction: p.progress, track: .secondary.opacity(0.3), fill: Color.accentColor).frame(width: 11, height: 11)
                        Text("\(Int((p.progress * 100).rounded()))%")
                    }
                    .foregroundStyle(.secondary)
                }
            }
            .font(.callout).monospacedDigit()
            .frame(width: 80, alignment: .trailing)
            Text(Format.bytes(model.estimatedSize(book)))
                .font(.callout).foregroundStyle(.secondary).monospacedDigit()
                .frame(width: 70, alignment: .trailing)
            AddToIPodButton(book: book)
                .frame(width: 150, alignment: .trailing)
        }
        .padding(.vertical, 6)
        .contentShape(Rectangle())
        .contextMenu { BookContextMenu(bookId: book.id) }
    }
}
