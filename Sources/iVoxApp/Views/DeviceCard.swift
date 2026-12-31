import IVoxCore
import SwiftUI

/// iPod illustration with name, generation and capacity bar (mockup D header card).
struct DeviceCard: View {
    var device: DeviceStatus
    var identity: DeviceIdentity?

    /// Unknown serial → silver (the drawn shuffle in the default case colour).
    private var colour: IPodColour { identity?.colour ?? .silver }
    private var tint: Color { identity == nil ? Theme.shuffleTeal : colour.tint }

    var body: some View {
        HStack(spacing: 34) {
            DeviceArtwork(colour: colour).frame(width: 150, height: 150)
            VStack(alignment: .leading, spacing: 6) {
                Text(device.name).font(.system(size: 26, weight: .semibold))
                Text(subtitle)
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

    private var subtitle: String {
        var parts: [String] = []
        if let identity { parts.append(identity.colour.displayName) }
        parts.append(identity?.generation ?? "4th generation")
        parts.append(Format.bytes(device.totalBytes))
        return parts.joined(separator: " · ")
    }
}
