import IVoxCore
import SwiftUI

/// "Up next" offers and the "Ready to remove" list, shown on On iPod and above the sync log.
struct ShelfSuggestions: View {
    @Environment(AppModel.self) private var model
    /// Re-renders when Settings › Finished books changes.
    @AppStorage(AppSettings.Keys.autoTidy) private var autoTidy = AppSettings.AutoTidy.ask.rawValue

    var body: some View {
        let offers = model.upNextOffers
        let ready = model.readyToRemove
        if !offers.isEmpty || !ready.isEmpty {
            VStack(spacing: 10) {
                ForEach(offers) { UpNextCard(offer: $0) }
                if !ready.isEmpty { ReadyToRemoveCard(books: ready) }
            }
        }
    }
}

/// Rounded tinted panel with an icon column, shared by the suggestion cards.
private struct SuggestionPanel<Content: View>: View {
    var symbol: String
    var tint: Color
    @ViewBuilder var content: Content

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.body.weight(.semibold))
                .foregroundStyle(tint)
                .frame(width: 30, height: 30)
                .background(tint.opacity(0.16), in: Circle())
            content.frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(14)
        .background(tint.opacity(0.07), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(tint.opacity(0.18)))
    }
}

/// "You finished The Long Field. Add Harvest Light (#2) to your iPod?" — one tap queues it.
struct UpNextCard: View {
    @Environment(AppModel.self) private var model
    var offer: UpNextOffer

    var body: some View {
        let series = offer.finished.series.first?.name ?? ""
        let blocker = model.addBlocker(for: offer.next)
        SuggestionPanel(symbol: "text.book.closed", tint: Color.accentColor) {
            HStack(spacing: 14) {
                CoverImage(bookId: offer.next.id, title: offer.next.title, author: offer.next.author, cornerRadius: 4)
                    .frame(width: 46)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Up next in \(series)").font(.caption.weight(.semibold)).textCase(.uppercase).foregroundStyle(Theme.accentText)
                    (Text("You finished ") + Text(offer.finished.title).italic() + Text(". Add ")
                     + Text(offer.next.title).fontWeight(.semibold)
                     + Text(offer.next.sequenceLabel(in: series).map { " (\($0))" } ?? "") + Text(" to your iPod?"))
                        .font(.callout)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(blocker?.reason ?? "\(Format.duration(offer.next.duration)) · \(Format.bytes(model.estimatedSize(offer.next)))")
                        .font(.caption).foregroundStyle(blocker == nil ? Color.secondary : .orange)
                }
                Spacer(minLength: 8)
                Button("Not now") { model.dismissedUpNext.insert(offer.next.id) }
                    .buttonStyle(.borderless)
                    .foregroundStyle(.secondary)
                Button { model.add(offer.next) } label: { Label("Add to iPod", systemImage: "plus") }
                    .buttonStyle(.borderedProminent)
                    .disabled(blocker != nil)
                    .help(blocker?.reason ?? "Download, convert and copy \(offer.next.title) to your iPod")
            }
        }
    }
}

/// Finished books on the iPod with one confirmed "Remove" for all of them. Nothing is removed without the confirm.
struct ReadyToRemoveCard: View {
    @Environment(AppModel.self) private var model
    var books: [BookOnDevice]
    @ViewState private var confirm = false

    var body: some View {
        SuggestionPanel(symbol: "checkmark.seal", tint: Theme.shuffleTeal) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Ready to remove").font(.body.weight(.semibold))
                        Text(subtitle).font(.callout).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(books.count == 1 ? "Remove…" : "Remove \(books.count) books…") { confirm = true }
                        .disabled(model.syncing || model.driver == nil)
                        .help(model.driver == nil ? "The iPod isn’t available" : "Remove these finished books from the iPod")
                }
                ForEach(books, id: \.libraryItemId) { b in
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark").font(.caption.weight(.bold)).foregroundStyle(Theme.shuffleTeal)
                        Text(b.title).font(.callout).lineLimit(1)
                        Text(b.author).font(.callout).foregroundStyle(.secondary).lineLimit(1)
                        Spacer()
                        if let size = size(b) { Text(Format.bytes(size)).font(.callout).foregroundStyle(.secondary).monospacedDigit() }
                    }
                }
            }
        }
        .confirmationDialog(books.count == 1 ? "Remove “\(books[0].title)” from the iPod?" : "Remove \(books.count) finished books from the iPod?",
                            isPresented: $confirm) {
            Button("Remove", role: .destructive) {
                let ids = books.map(\.libraryItemId)
                Task { await model.removeAll(ids) }
            }
        } message: {
            Text("\(books.map(\.title).joined(separator: ", ")). Their chapters are deleted from the iPod; your progress stays on Audiobookshelf.")
        }
    }

    private func size(_ b: BookOnDevice) -> Int64? { model.books.first { $0.id == b.libraryItemId }?.sizeBytes }

    private var subtitle: String {
        let total = books.compactMap(size).reduce(0, +)
        let what = books.count == 1 ? "A book you finished is still on your iPod" : "\(books.count) books you finished are still on your iPod"
        return total > 0 ? "\(what). Removing frees about \(Format.bytes(total))." : "\(what)."
    }
}
