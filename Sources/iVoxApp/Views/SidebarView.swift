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

/// Small iPod picture + name + connection state (sidebar and menu bar).
struct DeviceRow: View {
    @Environment(AppModel.self) private var model
    var showCapacity = false

    var body: some View {
        HStack(spacing: 10) {
            IPodIllustration().frame(width: 34, height: 34).opacity(model.device == nil ? 0.45 : 1)
            VStack(alignment: .leading, spacing: 1) {
                Text(model.device?.name ?? AppModel.deviceName).font(.callout.weight(.semibold))
                HStack(spacing: 4) {
                    Circle().fill(model.device == nil ? Color.secondary : .green).frame(width: 6, height: 6)
                    Text(stateText).font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
    }

    private var stateText: String {
        guard let d = model.device else { return model.deviceDisabled ? "Detection off" : "Not connected" }
        if model.syncing { return "Syncing…" }
        return showCapacity ? "Connected · \(Format.bytes(d.totalBytes))" : "Connected"
    }
}
