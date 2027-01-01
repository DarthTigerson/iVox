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
                    if s == .onIPod {
                        Label(s.title, systemImage: s.symbol).tag(s)
                            .badge(model.device?.books.count ?? 0)
                    } else {
                        Label(s.title, systemImage: s.symbol).tag(s)
                    }
                }
            } header: {
                SidebarBrand()
            }
        }
        .scrollContentBackground(.hidden)
        .safeAreaInset(edge: .bottom, spacing: 0) { SidebarFooter() }
        .background(Color.accentColor.opacity(0.14))
        .navigationSplitViewColumnWidth(min: 210, ideal: 230, max: 290)
    }
}

/// "iVox" wordmark with the waveform logo at the top of the sidebar.
struct SidebarBrand: View {
    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: "waveform").foregroundStyle(Theme.accentText)
            Text("iVox")
        }
        .font(.system(size: 20, weight: .semibold))
        .foregroundStyle(.primary)
        .padding(.top, 4).padding(.bottom, 10)
        .accessibilityAddTraits(.isHeader)
    }
}
