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
                        ShelfSuggestions().padding(.bottom, 6)
                        ForEach(model.log) { SyncLogRow(entry: $0) }
                    }
                    .padding(.horizontal, 26)
                    .padding(.vertical, 20)
                }
            }
        }
        .navigationTitle("Sync history")
        .toolbar {
            ToolbarItem { SyncNowButton() }
        }
    }
}
