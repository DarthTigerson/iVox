import IVoxCore
import SwiftUI

/// A book on the iPod: cover, title, "Chapter 8 of 21" + % bar, size, remove (with confirmation).
struct OnIPodBookRow: View {
    @Environment(AppModel.self) private var model
    var book: BookOnDevice
    @ViewState private var confirmRemove = false

    var body: some View {
        let position = model.device?.positions[book.libraryItemId]
            ?? model.log.lazy.compactMap { $0.books.first { $0.libraryItemId == book.libraryItemId }?.position }.first ?? 0
        let fraction = book.duration > 0 ? min(1, position / book.duration) : 0
        HStack(spacing: 16) {
            CoverImage(bookId: book.libraryItemId, title: book.title, author: book.author, cornerRadius: 4).frame(width: 54)
            VStack(alignment: .leading, spacing: 3) {
                Text(book.title).font(.body.weight(.semibold)).lineLimit(1)
                Text("\(book.author) · \(Format.duration(book.duration))").font(.callout).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 12)
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text("Chapter \(book.chapterIndex(at: position) + 1) of \(book.chapters.count)")
                    Spacer()
                    Text("\(Int((fraction * 100).rounded()))%").fontWeight(.semibold)
                }
                .font(.callout).monospacedDigit()
                ProgressBar(fraction: fraction, fill: Theme.shuffleTeal, height: 4)
            }
            .frame(width: 210)
            Text(size).font(.callout).foregroundStyle(.secondary).monospacedDigit().frame(width: 70, alignment: .trailing)
            Group {
                if model.removing.contains(book.libraryItemId) {
                    ProgressView().controlSize(.small)
                } else {
                    Button { confirmRemove = true } label: { Image(systemName: "minus.circle").font(.title3) }
                        .buttonStyle(.borderless)
                        .foregroundStyle(.secondary)
                        .help("Remove from iPod")
                        .disabled(model.syncing || model.driver == nil)
                }
            }
            .frame(width: 28)
        }
        .padding(.vertical, 8)
        .confirmationDialog("Remove “\(book.title)” from the iPod?", isPresented: $confirmRemove) {
            Button("Remove", role: .destructive) { Task { await model.remove(bookId: book.libraryItemId) } }
        } message: {
            Text("Its chapters are deleted from the iPod. Your progress stays on Audiobookshelf.")
        }
    }

    private var size: String {
        if let b = model.books.first(where: { $0.id == book.libraryItemId }) { return Format.bytes(b.sizeBytes) }
        return ""
    }
}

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
            Text(Format.bytes(book.sizeBytes)).font(.callout).foregroundStyle(.secondary).monospacedDigit().frame(width: 70, alignment: .trailing)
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
