import IVoxCore
import SwiftUI

/// Phase label + bar for a book being put on the iPod.
struct InstallProgressView: View {
    var phase: InstallPhase
    var compact = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(phase.label)
                .font(compact ? .caption : .callout)
                .foregroundStyle(isFailed ? AnyShapeStyle(.red) : AnyShapeStyle(Theme.accentText))
                .lineLimit(1)
            if let f = phase.fraction {
                ProgressBar(fraction: f, fill: Color.accentColor, height: 4)
            } else if !isFailed {
                ProgressView().progressViewStyle(.linear).controlSize(.small)
            }
        }
    }

    private var isFailed: Bool { if case .failed = phase { true } else { false } }
}
