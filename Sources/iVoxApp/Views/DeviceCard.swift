import SwiftUI

/// iPod illustration with name, generation and capacity bar (mockup D header card).
struct DeviceCard: View {
    var device: DeviceStatus

    var body: some View {
        HStack(spacing: 34) {
            IPodIllustration().frame(width: 150, height: 150)
            VStack(alignment: .leading, spacing: 6) {
                Text(device.name).font(.system(size: 26, weight: .semibold))
                Text("4th generation · \(Format.bytes(device.totalBytes))")
                    .font(.title3).foregroundStyle(.secondary)
                Spacer().frame(height: 14)
                ProgressBar(fraction: device.usedFraction, fill: Theme.shuffleTeal, height: 9)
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
            LinearGradient(colors: [Theme.shuffleTeal.opacity(0.25), .clear], startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.primary.opacity(0.08)))
    }
}
