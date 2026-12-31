import SwiftUI

/// Thin rounded progress/capacity bar.
struct ProgressBar: View {
    var fraction: Double
    var fill: Color = .accentColor
    var track: Color = .primary.opacity(0.1)
    var height: CGFloat = 4

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(track)
                Capsule().fill(fill).frame(width: max(fraction > 0 ? height : 0, geo.size.width * min(1, max(0, fraction))))
            }
        }
        .frame(height: height)
        .accessibilityElement()
        .accessibilityValue("\(Int((fraction * 100).rounded())) percent")
    }
}
