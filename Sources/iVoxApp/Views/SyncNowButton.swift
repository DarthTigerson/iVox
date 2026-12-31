import IVoxCore
import SwiftUI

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
