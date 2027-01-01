import IVoxCore
import SwiftUI

/// Bottom of the sidebar: compact weekly stats (→ Stats), the iPod (→ On iPod), Audiobookshelf status (→ Server).
struct SidebarFooter: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            SidebarBlock(screen: .stats, help: "Show listening stats") {
                WeeklyStatsView()
            }
            Divider().padding(.horizontal, 8).padding(.vertical, 2)
            SidebarBlock(screen: .onIPod, help: "Show what’s on your iPod") {
                HStack {
                    DeviceRow(showFree: true)
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                }
            }
            .accessibilityLabel("On iPod")
            SidebarBlock(screen: .server, help: model.serverConfig?.baseURL.absoluteString ?? "Connect to Audiobookshelf") {
                HStack {
                    StatusDot(text: "Audiobookshelf", color: serverColor)
                    Spacer(minLength: 0)
                    Text(serverText).font(.caption).foregroundStyle(.secondary)
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                }
            }
            .accessibilityLabel("Server, \(serverText)")
        }
        .padding(.horizontal, 10)
        .padding(.bottom, 10)
    }

    private var serverColor: Color {
        switch model.auth {
        case .signedIn: .green
        case .unreachable, .needsSignIn: .orange
        default: .secondary
        }
    }

    private var serverText: String {
        switch model.auth {
        case .signedIn: "Connected"
        case .connecting: "Connecting…"
        case .unreachable: "Offline"
        case .needsSignIn: "Sign in"
        case .signedOut: "Not set up"
        }
    }
}

/// A pinned sidebar block that selects `screen`, highlighted like a list row when selected.
struct SidebarBlock<Content: View>: View {
    @Environment(AppModel.self) private var model
    var screen: Screen
    var help: String
    @ViewBuilder var content: Content

    var body: some View {
        let selected = model.selection == screen
        Button { model.selection = screen } label: {
            content
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(selected ? Color.accentColor.opacity(0.22) : .clear))
                .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
