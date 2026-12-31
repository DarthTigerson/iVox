import IVoxCore
import SwiftUI

struct SidebarFooter: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Divider()
            StatusDot(text: "Audiobookshelf", color: serverColor)
                .help(model.serverConfig?.baseURL.absoluteString ?? "Not connected")
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 12)
    }

    private var serverColor: Color {
        switch model.auth {
        case .signedIn: .green
        case .unreachable, .needsSignIn: .orange
        default: .secondary
        }
    }
}
