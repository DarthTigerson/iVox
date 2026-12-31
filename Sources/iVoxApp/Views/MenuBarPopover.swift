import IVoxCore
import SwiftUI

/// Menu-bar popover (mockup B): device, today's listening + streak, last sync, Sync now.
struct MenuBarPopover: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        let today = ListeningStats.minutesPerDay(model.log, endingOn: Date(), days: 1).first?.minutes ?? 0
        let streak = ListeningStats.streak(model.log, today: Date())
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("iVox", systemImage: "waveform").font(.headline).foregroundStyle(Theme.accent)
                    .labelStyle(.titleAndIcon)
                Spacer()
                // The only way into Settings when "Show in Dock" is off (no app menu then).
                Button {
                    openSettings()
                    NSApp.activate()
                } label: { Image(systemName: "gearshape") }
                    .buttonStyle(.borderless)
                    .help("Settings")
                Button {
                    openWindow(id: "main")
                    NSApp.activate()
                } label: { Image(systemName: "arrow.up.right") }
                    .buttonStyle(.borderless)
                    .help("Open iVox")
            }
            Divider()
            DeviceRow(showCapacity: true)
            HStack {
                Label("\(Format.listened(today * 60)) today", systemImage: "headphones")
                Spacer()
                if streak > 0 { Text("\(streak)-day streak") }
            }
            .font(.callout.weight(.medium))
            .foregroundStyle(Theme.accent)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(Theme.accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            HStack {
                Text("Last sync")
                Spacer()
                Text(model.syncing ? "Syncing…" : model.log.first.map { Format.syncDate($0.date) } ?? "Never")
                    .foregroundStyle(.secondary)
            }
            .font(.callout)
            if let e = model.log.first, !e.errors.isEmpty, !model.syncing {
                Label(e.errors[0], systemImage: "exclamationmark.triangle.fill")
                    .font(.caption).foregroundStyle(.orange).lineLimit(2)
            }
            Button { Task { await model.syncNow() } } label: {
                Label("Sync now", systemImage: "arrow.triangle.2.circlepath")
                    .labelStyle(.titleAndIcon)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(!model.canSync)
            .help(model.syncBlockedReason ?? "Send listening to Audiobookshelf now")
        }
        .padding(14)
        .frame(width: 280)
        .tint(Theme.accent)
    }
}
