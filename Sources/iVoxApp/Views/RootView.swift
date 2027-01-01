import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        NavigationSplitView {
            SidebarView()
        } detail: {
            switch model.selection ?? .library {
            case .server: ServerView()
            case .library: LibraryView()
            case .onIPod: OnIPodView()
            case .sync: SyncLogView()
            case .stats: StatsView()
            }
        }
        .alert("iVox", isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })) {
            Button("OK") { model.errorMessage = nil }
        } message: {
            Text(model.errorMessage ?? "")
        }
    }
}
