import IVoxCore
import SwiftUI

/// Small iPod picture + name + connection state (sidebar and menu bar).
struct DeviceRow: View {
    @Environment(AppModel.self) private var model
    var showCapacity = false
    /// Sidebar: "N books" after the connection state.
    var bookCount: Int?
    /// Sidebar: "882 MB free" after the connection state.
    var showFree = false

    var body: some View {
        HStack(spacing: 10) {
            DeviceArtwork(colour: model.device == nil ? nil : (model.deviceColour ?? .silver), revision: model.deviceRevision)
                .help(model.deviceModelLabel ?? "iPod")
                .frame(width: 34, height: 34).opacity(model.device == nil ? 0.45 : 1)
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
        if showCapacity { return "Connected · \(Format.bytes(d.totalBytes))" }
        if showFree { return "\(Format.bytes(d.freeBytes)) free" }
        if let bookCount { return bookCount == 1 ? "1 book" : "\(bookCount) books" }
        return "Connected"
    }
}
