import IVoxCore
import SwiftUI

/// Window footer (mockup A): library summary on the left, last sync time and Sync now on the right.
struct LibraryStatusBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 12) {
            Text(summary).lineLimit(1)
            Spacer()
            Text(lastSynced).lineLimit(1)
            Button { Task { await model.syncNow() } } label: {
                if model.syncing {
                    HStack(spacing: 6) { ProgressView().controlSize(.mini); Text("Syncing…") }
                } else {
                    Label("Sync Now", systemImage: "arrow.triangle.2.circlepath")
                        .imageScale(.small)
                        .padding(.horizontal, 2)
                }
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.regular)
            .disabled(!model.canSync)
            .help(model.syncBlockedReason ?? "Send listening to Audiobookshelf now")
        }
        .font(.callout)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 20)
        .padding(.vertical, 6)
        .background(.bar)
        .overlay(alignment: .top) { Divider() }
    }

    private var summary: String {
        var parts: [String] = []
        if !model.books.isEmpty { parts.append("\(model.books.count) books") }
        if let d = model.device {
            parts.append("\(d.books.count) on iPod")
            parts.append("\(Format.bytes(d.freeBytes)) free")
        } else {
            parts.append("No iPod connected")
        }
        return parts.joined(separator: " · ")
    }

    private var lastSynced: String {
        guard let e = model.log.first else { return "Not synced yet" }
        let time = e.date.formatted(date: .omitted, time: .shortened)
        return Calendar.current.isDateInToday(e.date) ? "Last synced at \(time)" : "Last synced \(Format.syncDate(e.date))"
    }
}
