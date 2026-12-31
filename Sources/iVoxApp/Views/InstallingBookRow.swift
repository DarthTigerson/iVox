import IVoxCore
import SwiftUI

/// A book still being added: phase + bar, cancel/dismiss.
struct InstallingBookRow: View {
    @Environment(AppModel.self) private var model
    var book: ABSBook
    var phase: InstallPhase

    var body: some View {
        HStack(spacing: 16) {
            CoverImage(bookId: book.id, title: book.title, author: book.author, cornerRadius: 4).frame(width: 54)
            VStack(alignment: .leading, spacing: 3) {
                Text(book.title).font(.body.weight(.semibold)).lineLimit(1)
                Text("\(book.author) · \(Format.duration(book.duration))").font(.callout).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 12)
            InstallProgressView(phase: phase).frame(width: 210)
            Text(Format.bytes(model.estimatedSize(book))).font(.callout).foregroundStyle(.secondary).monospacedDigit().frame(width: 70, alignment: .trailing)
            Button { model.cancelInstall(book.id) } label: { Image(systemName: "xmark").font(.callout.weight(.semibold)) }
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
                .disabled(phase == .copying)
                .help(phase.isActive ? "Stop adding" : "Dismiss")
                .frame(width: 28)
        }
        .padding(.vertical, 8)
    }
}
