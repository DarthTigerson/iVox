import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        NavigationSplitView {
            List(Screen.allCases, selection: $model.selection) { s in
                Label(s.title, systemImage: s.symbol).tag(s)
            }
            .navigationSplitViewColumnWidth(min: 190, ideal: 210, max: 260)
        } detail: {
            switch model.selection ?? .library {
            case .server: ServerView()
            case .library: LibraryView()
            case .onIPod: OnIPodView()
            default:
                Text(model.selection?.title ?? "iVox")
                    .font(.system(.largeTitle, design: .serif))
            }
        }
        .tint(Theme.accent)
        .alert("iVox", isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })) {
            Button("OK") { model.errorMessage = nil }
        } message: {
            Text(model.errorMessage ?? "")
        }
    }
}
