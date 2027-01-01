import AppKit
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
            DeviceSplitButton()
            SidebarBlock(screen: .server, help: model.serverConfig?.baseURL.absoluteString ?? "Connect to Audiobookshelf") {
                HStack {
                    StatusDot(text: "Audiobookshelf", color: serverColor)
                    Spacer(minLength: 0)
                    Text(serverText).font(.caption).foregroundStyle(.secondary)
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                }
            }
            .contextMenu {
                Button("Server Settings") { model.selection = .server }
                if let url = model.serverConfig?.baseURL {
                    Button("Open Audiobookshelf in Browser") { NSWorkspace.shared.open(url) }
                }
                Divider()
                Button("Reload Library") { Task { await model.loadLibrary() } }
                    .disabled(model.loadingBooks || !model.isLoggedIn)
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

/// One capsule, two actions (mockup V5 "Labelled eject"): the left part opens On iPod, a thin divider, and a
/// labelled Eject on the right.
struct DeviceSplitButton: View {
    @Environment(AppModel.self) private var model
    @ViewState private var hoverOpen = false
    @ViewState private var hoverEject = false

    var body: some View {
        let selected = model.selection == .onIPod
        let canEject = model.ejectBlockedReason == nil
        HStack(spacing: 0) {
            Button { model.selection = .onIPod } label: {
                DeviceRow(showFree: true)
                    .padding(.leading, 8).padding(.trailing, 6).padding(.vertical, 6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(hoverOpen && !selected ? Color.primary.opacity(0.05) : .clear)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { hoverOpen = $0 }
            .help("Show what’s on your iPod")
            .accessibilityLabel("On iPod")

            // Only offer Eject when there is something to eject.
            if model.device != nil {
                Rectangle().fill(Color.primary.opacity(0.12)).frame(width: 1).padding(.vertical, 8)

                Button { Task { await model.ejectDevice() } } label: {
                    VStack(spacing: 1) {
                        if model.ejecting {
                            ProgressView().controlSize(.mini).frame(height: 14)
                        } else {
                            Image(systemName: "eject.fill").font(.system(size: 12, weight: .semibold)).frame(height: 14)
                        }
                        Text(model.ejecting ? "Ejecting" : "Eject").font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundStyle(hoverEject && canEject ? Color.primary : Color.secondary)
                    .frame(width: 46)
                    .frame(maxHeight: .infinity)
                    .background(hoverEject && canEject ? Color.primary.opacity(0.06) : .clear)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!canEject || model.ejecting)
                .onHover { hoverEject = $0 }
                .help(model.ejectBlockedReason ?? "Eject the iPod so it’s safe to unplug")
                .accessibilityLabel("Eject iPod")
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .contextMenu {
            Button("Show on iPod") { model.selection = .onIPod }
            if model.device != nil {
                Button(model.syncing ? "Syncing…" : "Sync Now") { Task { await model.syncNow() } }
                    .disabled(!model.canSync)
                Divider()
                Button("Eject") { Task { await model.ejectDevice() } }
                    .disabled(model.ejectBlockedReason != nil || model.ejecting)
            }
        }
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(selected ? Color.accentColor.opacity(0.22) : Color.primary.opacity(0.035)))
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
