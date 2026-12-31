import IVoxCore
import SwiftUI

/// Navigation, weekly listening, and (pinned at the bottom) the iPod and server status.
struct SidebarView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        List(selection: $model.selection) {
            Section {
                ForEach(Screen.allCases) { s in
                    Label(s.title, systemImage: s.symbol)
                        .badge(s == .onIPod ? (model.device?.books.count ?? 0) : 0)
                        .tag(s)
                }
            }
            Section {
                WeeklyStatsView().padding(.vertical, 6)
            }
            .selectionDisabled()
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { SidebarFooter() }
        .navigationSplitViewColumnWidth(min: 200, ideal: 220, max: 280)
    }
}
