import IVoxCore
import SwiftUI

struct SidebarFooter: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Devices").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            Button { model.selection = .onIPod } label: { DeviceRow() }
                .buttonStyle(.plain)
            Divider()
            StatusDot(text: "Audiobookshelf", color: serverColor)
                .help(model.serverConfig?.baseURL.absoluteString ?? "Not connected")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private var serverColor: Color {
        switch model.auth {
        case .signedIn: .green
        case .unreachable, .needsSignIn: .orange
        default: .secondary
        }
    }
}
