import IVoxCore
import SwiftUI

/// Mockup D: the iPod with capacity, the last sync, a Finder warning and the books on it.
struct OnIPodView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Group {
            if let device = model.device {
                content(device)
            } else {
                ContentUnavailableView {
                    Label("No iPod connected", systemImage: "ipodshuffle.gen4")
                } description: {
                    Text(model.deviceDisabled
                         ? "iPod detection is turned off for this launch (IVOX_DISABLE_DEVICE)."
                         : "Plug in your iPod shuffle. iVox sends your listening to Audiobookshelf as soon as it appears.")
                }
            }
        }
        .navigationTitle("On iPod")
        .toolbar {
            if model.device != nil {
                ToolbarItem { StatusDot(text: model.syncing ? "Syncing…" : "Connected", color: model.syncing ? .orange : .green).padding(.horizontal, 6) }
                ToolbarItem { SyncNowButton() }
            }
        }
    }

    private func content(_ device: DeviceStatus) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                DeviceCard(device: device)
                LastSyncRow()
                Divider()
                Banner(symbol: "exclamationmark.triangle.fill", tint: .orange,
                       text: "Don’t sync this iPod with Finder — it erases iVox books and resets positions.")
                HStack {
                    Text("Audiobooks").font(.system(size: 20, weight: .semibold))
                    Spacer()
                    Button { model.selection = .library } label: { Label("Add books", systemImage: "plus") }
                        .buttonStyle(.borderless)
                }
                .padding(.top, 8)
                VStack(spacing: 0) {
                    ForEach(device.books, id: \.libraryItemId) { book in
                        OnIPodBookRow(book: book)
                        Divider()
                    }
                    ForEach(installing, id: \.0.id) { book, phase in
                        InstallingBookRow(book: book, phase: phase)
                        Divider()
                    }
                }
                if device.books.isEmpty && installing.isEmpty {
                    Text("No audiobooks yet. Add some from your Library.")
                        .foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(.vertical, 24)
                }
            }
            .padding(.horizontal, 26)
            .padding(.vertical, 20)
        }
    }

    private var installing: [(ABSBook, InstallPhase)] {
        model.books.compactMap { b in model.installs[b.id].map { (b, $0) } }
    }
}

/// Prominent "Sync now" (disabled while a sync runs or without a signed-in server).
struct SyncNowButton: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Button { Task { await model.syncNow() } } label: {
            Label("Sync now", systemImage: "arrow.triangle.2.circlepath")
                .labelStyle(.titleAndIcon)
        }
        .buttonStyle(.borderedProminent)
        .disabled(!model.canSync)
        .help(model.syncBlockedReason ?? "Send listening to Audiobookshelf now")
    }
}
