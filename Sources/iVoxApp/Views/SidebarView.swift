import IVoxCore
import SwiftUI

/// Library and Sync history on top; stats, the iPod and the server status pinned at the bottom.
/// The whole sidebar sits on a soft tint of the system accent colour.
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
        }
        .scrollContentBackground(.hidden)
        .safeAreaInset(edge: .bottom, spacing: 0) { SidebarFooter() }
        .background(Color.accentColor.opacity(0.14))
        .navigationSplitViewColumnWidth(min: 210, ideal: 230, max: 290)
    }
}
