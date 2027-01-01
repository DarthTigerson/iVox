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
        .confirmationDialog(removalTitle, isPresented: Binding(get: { model.pendingRemoval != nil },
                                                               set: { if !$0 { model.pendingRemoval = nil } })) {
            Button("Remove", role: .destructive) {
                if let id = model.pendingRemoval { Task { await model.remove(bookId: id) } }
                model.pendingRemoval = nil
            }
        } message: {
            Text("Its chapters are deleted from the iPod. Your progress stays on Audiobookshelf.")
        }
        .alert("iVox", isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })) {
            Button("OK") { model.errorMessage = nil }
        } message: {
            Text(model.errorMessage ?? "")
        }
    }

    private var removalTitle: String {
        guard let id = model.pendingRemoval else { return "Remove from the iPod?" }
        let title = model.device?.books.first { $0.libraryItemId == id }?.title ?? model.books.first { $0.id == id }?.title
        return title.map { "Remove “\($0)” from the iPod?" } ?? "Remove from the iPod?"
    }
}
