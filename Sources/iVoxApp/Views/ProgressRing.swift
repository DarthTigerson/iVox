import IVoxCore
import SwiftUI

/// Tiny circular progress indicator for cover badges.
struct ProgressRing: View {
    var fraction: Double
    var track: Color = .white.opacity(0.3)
    var fill: Color = .white
    var body: some View {
        ZStack {
            Circle().stroke(track, lineWidth: 2)
            Circle().trim(from: 0, to: fraction).stroke(fill, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
    }
}
