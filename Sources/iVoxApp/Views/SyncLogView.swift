import IVoxCore
import SwiftUI

/// Every sync, newest first: when, how much was listened, per-book lines, problems.
struct SyncLogView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Group {
            if model.log.isEmpty {
                ContentUnavailableView {
                    Label("No syncs yet", systemImage: "arrow.triangle.2.circlepath")
                } description: {
                    Text("Each time you plug in your iPod, iVox sends what you listened to Audiobookshelf and lists it here.")
                }
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        ForEach(model.log) { SyncLogRow(entry: $0) }
                    }
                    .padding(.horizontal, 26)
                    .padding(.vertical, 20)
                }
            }
        }
        .navigationTitle("Sync")
        .toolbar {
            ToolbarItem { SyncNowButton() }
        }
    }
}

struct SyncLogRow: View {
    var entry: SyncLogEntry

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            icon.frame(width: 30, height: 30)
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    Text(entry.headline).font(.body.weight(.semibold))
                    Spacer()
                    Text(Format.syncDate(entry.date)).font(.callout).foregroundStyle(.secondary)
                }
                ForEach(entry.books, id: \.libraryItemId) { book in
                    HStack(spacing: 6) {
                        Image(systemName: book.isFinished ? "checkmark.seal.fill" : "book.closed")
                            .foregroundStyle(book.isFinished ? .green : .secondary)
                            .frame(width: 16)
                        Text(book.title).fontWeight(.medium)
                        Text("— \(entry.line(for: book))").foregroundStyle(.secondary)
                    }
                    .font(.callout)
                }
                ForEach(entry.errors, id: \.self) { e in
                    Label(e, systemImage: "exclamationmark.triangle.fill")
                        .font(.callout)
                        .foregroundStyle(.orange)
                        .textSelection(.enabled)
                }
            }
        }
        .padding(14)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.primary.opacity(0.06)))
    }

    @ViewBuilder private var icon: some View {
        if !entry.errors.isEmpty {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange).font(.title3)
        } else {
            Image(systemName: entry.listened >= 30 ? "headphones" : "checkmark")
                .font(.callout.weight(.bold))
                .foregroundStyle(Theme.accent)
                .frame(width: 30, height: 30)
                .background(Theme.accent.opacity(0.16), in: Circle())
        }
    }
}
