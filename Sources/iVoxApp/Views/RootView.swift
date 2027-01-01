import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        NavigationSplitView {
            SidebarView()
        } detail: {
            Group {
                switch model.selection ?? .library {
                case .server: ServerView()
                case .library: LibraryView()
                case .onIPod: OnIPodView()
                case .sync: SyncLogView()
                case .stats: StatsView()
                }
            }
            // Fill the window so the footer stays at the bottom even when a page's content is short.
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .safeAreaInset(edge: .bottom, spacing: 0) { LibraryStatusBar() }
        }
        .alert("iVox", isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })) {
            Button("OK") { model.errorMessage = nil }
        } message: {
            Text(model.errorMessage ?? "")
        }
    }
}
