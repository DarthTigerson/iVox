import IVoxCore
import SwiftUI

/// Navigation, the iPod (selecting it opens On iPod), weekly listening, and the server status pinned at the bottom.
struct SidebarView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        List(selection: $model.selection) {
            Section {
                ForEach(Screen.navItems) { s in
                    Label(s.title, systemImage: s.symbol).tag(s)
                }
            }
            Section("Devices") {
                // A real list row, so it gets the same selection highlight and arrow-key navigation as the rows above.
                DeviceRow()
                    .badge(model.device?.books.count ?? 0)
                    .tag(Screen.onIPod)
                    .help("Show what’s on your iPod")
                    .accessibilityLabel("On iPod")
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
