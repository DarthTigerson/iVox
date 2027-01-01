import IVoxCore
import SwiftUI

/// iPod illustration with name, generation and capacity bar (mockup D header card).
struct DeviceCard: View {
    @Environment(AppModel.self) private var model
    var device: DeviceStatus
    var identity: DeviceIdentity?

    /// Owner override, else the serial lookup; unknown serial → silver (the default case colour).
    private var colour: IPodColour { model.deviceColour ?? .silver }
    private var tint: Color { identity == nil ? Theme.shuffleTeal : colour.tint }

    var body: some View {
        HStack(spacing: 34) {
            DeviceArtwork(colour: colour, revision: model.deviceRevision).frame(width: 150, height: 150)
            VStack(alignment: .leading, spacing: 6) {
                Text(device.name).font(.system(size: 26, weight: .semibold))
                HStack(spacing: 6) {
                    Text(subtitle)
                    if identity != nil { colourMenu }
                }
                .font(.title3).foregroundStyle(.secondary)
                Spacer().frame(height: 14)
                ProgressBar(fraction: device.usedFraction, fill: tint, height: 9)
                HStack {
                    Text("\(Format.bytes(device.usedBytes)) of \(Format.bytes(device.totalBytes)) used")
                    Spacer()
                    Text("\(Format.bytes(device.freeBytes)) free")
                }
                .font(.callout)
                .monospacedDigit()
            }
            .frame(maxWidth: 440)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 30)
        .padding(.vertical, 24)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .background(
            LinearGradient(colors: [tint.opacity(0.25), .clear], startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.primary.opacity(0.08)))
    }

    /// "Wrong colour?" — pick the case colour by hand; Automatic goes back to the serial lookup.
    private var colourMenu: some View {
        Menu {
            Button("Automatic (\(identity?.colour.displayName ?? "Silver"), \(identity?.revision?.title ?? "unknown year"))") {
                model.setDeviceColour(nil)
            }
            ForEach(ShuffleRevision.allCases, id: \.self) { r in
                Section(r.title) {
                    ForEach(r.colours, id: \.self) { c in
                        Button { model.setDeviceColour((r, c)) } label: {
                            if c == colour && r == model.deviceRevision { Label(c.displayName, systemImage: "checkmark") }
                            else { Text(c.displayName) }
                        }
                    }
                }
            }
        } label: {
            Image(systemName: "paintpalette")
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Wrong colour? Choose your iPod's colour")
    }

    private var subtitle: String {
        var parts: [String] = []
        if identity != nil { parts.append(colour.displayName) }
        parts.append(model.deviceRevision.map { "iPod shuffle (4th generation, \($0.title))" } ?? identity?.generation ?? "4th generation")
        parts.append(Format.bytes(device.totalBytes))
        return parts.joined(separator: " · ")
    }
}
