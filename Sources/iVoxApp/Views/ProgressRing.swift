import IVoxCore
import SwiftUI

/// Tiny circular progress indicator for cover badges.
struct ProgressRing: View {
    var fraction: Double
    var body: some View {
        ZStack {
            Circle().stroke(.white.opacity(0.3), lineWidth: 2)
            Circle().trim(from: 0, to: fraction).stroke(.white, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
    }
}
