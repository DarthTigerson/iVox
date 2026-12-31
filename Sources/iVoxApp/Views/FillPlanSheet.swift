import IVoxCore
import SwiftUI

/// The "Fill my shuffle" plan (titles + sizes) with a confirm. Confirming queues every book for the iPod.
struct FillPlanSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var plan: [ABSBook]
    var onConfirm: () -> Void

    var body: some View {
        let total = plan.map(model.estimatedSize).reduce(0, +)
        let freeAfter = max(0, (model.device?.freeBytes ?? 0) - model.reservedBytes - total)
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: "wand.and.stars").font(.title2).foregroundStyle(Theme.accent)
                Text("Fill my shuffle").font(.title2.weight(.semibold))
            }
            Text("Books you’re reading come first (most recent first), then the next book of each series you’re reading.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if plan.isEmpty {
                Text("Nothing to add: no book you’re reading, or next in a series, fits in the free space.")
                    .padding(.vertical, 20).frame(maxWidth: .infinity)
            } else {
                VStack(spacing: 0) {
                    ForEach(plan) { book in
                        HStack(spacing: 12) {
                            CoverImage(bookId: book.id, title: book.title, author: book.author, cornerRadius: 3).frame(width: 36)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(book.title).font(.body.weight(.medium)).lineLimit(1)
                                Text(reason(book)).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                            Spacer()
                            Text(Format.bytes(model.estimatedSize(book))).font(.callout).foregroundStyle(.secondary).monospacedDigit()
                        }
                        .padding(.vertical, 6)
                        if book.id != plan.last?.id { Divider() }
                    }
                }
                HStack {
                    Text("Adds \(Format.bytes(total))").fontWeight(.semibold)
                    Spacer()
                    Text("\(Format.bytes(freeAfter)) stays free").foregroundStyle(.secondary)
                }
                .font(.callout).monospacedDigit()
            }
            HStack {
                Spacer()
                Button(plan.isEmpty ? "OK" : "Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                if !plan.isEmpty {
                    Button(plan.count == 1 ? "Add 1 Book" : "Add \(plan.count) Books") {
                        onConfirm()
                        dismiss()
                    }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                }
            }
        }
        .padding(20)
        .frame(width: 460)
        .tint(Theme.accent)
    }

    private func reason(_ book: ABSBook) -> String {
        if model.readStatus(book) == .reading, let p = model.progress[book.id] {
            return "\(book.author) · Reading, \(Int((p.progress * 100).rounded()))%"
        }
        if let series = book.series.first {
            return "\(book.author) · Next in \(series.name)" + (series.sequence.map { " (#\($0))" } ?? "")
        }
        return book.author
    }
}
