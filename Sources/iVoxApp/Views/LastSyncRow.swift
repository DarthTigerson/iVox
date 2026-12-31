import IVoxCore
import SwiftUI

/// "✓ +42 min listened · Chapter 7 finished / Pushed to Audiobookshelf · 9:41 AM  ›" — opens the Sync log.
struct LastSyncRow: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Button { model.selection = .sync } label: {
            HStack(spacing: 12) {
                icon.frame(width: 30, height: 30)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.body.weight(.semibold))
                    Text(subtitle).font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(.tertiary)
            }
            .contentShape(Rectangle())
            .padding(.vertical, 8)
        }
        .buttonStyle(.plain)
        .help("Open the sync log")
    }

    @ViewBuilder private var icon: some View {
        if model.syncing {
            ProgressView().controlSize(.small)
        } else if let e = model.log.first, !e.errors.isEmpty {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange).font(.title3)
        } else if model.log.first != nil {
            Image(systemName: "checkmark").font(.callout.weight(.bold)).foregroundStyle(Theme.shuffleTeal)
                .frame(width: 30, height: 30).background(Theme.shuffleTeal.opacity(0.18), in: Circle())
        } else {
            Image(systemName: "arrow.triangle.2.circlepath").foregroundStyle(.secondary).font(.title3)
        }
    }

    private var title: String {
        if model.syncing { return "Syncing with Audiobookshelf…" }
        return model.log.first?.headline ?? "Not synced yet"
    }

    private var subtitle: String {
        if model.syncing { return "Reading listening from the iPod" }
        guard let e = model.log.first else { return "Listening is sent to Audiobookshelf every time you plug in" }
        return Calendar.current.isDateInToday(e.date) ? e.subline : "\(e.subline) · \(Format.syncDate(e.date))"
    }
}
