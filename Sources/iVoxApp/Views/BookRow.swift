import IVoxCore
import SwiftUI

/// List-mode library row: small cover, title/author, progress, size, add button.
struct BookRow: View {
    @Environment(AppModel.self) private var model
    var book: ABSBook

    var body: some View {
        HStack(spacing: 14) {
            CoverImage(bookId: book.id, title: book.title, author: book.author, cornerRadius: 4)
                .frame(width: 48)
            VStack(alignment: .leading, spacing: 2) {
                Text(book.title).font(.body.weight(.semibold)).lineLimit(1)
                Text("\(book.author) · \(Format.duration(book.duration))")
                    .font(.callout).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            if let p = model.progress[book.id], p.progress > 0 {
                Text(p.isFinished ? "Finished" : "\(Int((p.progress * 100).rounded()))%")
                    .font(.callout).foregroundStyle(.secondary).monospacedDigit()
                    .frame(width: 70, alignment: .trailing)
            }
            Text(Format.bytes(book.sizeBytes))
                .font(.callout).foregroundStyle(.secondary).monospacedDigit()
                .frame(width: 70, alignment: .trailing)
            AddToIPodButton(book: book)
                .frame(width: 150, alignment: .trailing)
        }
        .padding(.vertical, 6)
    }
}
