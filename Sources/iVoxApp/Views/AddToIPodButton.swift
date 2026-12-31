import IVoxCore
import SwiftUI

/// "+ Add to iPod", or the book's state: on iPod, being added (with phase), failed (retry), or why it can't be added.
struct AddToIPodButton: View {
    @Environment(AppModel.self) private var model
    var book: ABSBook
    var prominentOnDark = false

    var body: some View {
        let phase = model.installs[book.id]
        let blocker = model.addBlocker(for: book)
        Group {
            if let phase, phase.isActive {
                InstallProgressView(phase: phase, compact: true)
                    .frame(maxWidth: 170)
            } else if blocker == .onDevice {
                Label("On iPod", systemImage: "checkmark.circle.fill")
                    .font(.callout.weight(.medium))
                    .foregroundStyle(prominentOnDark ? .white : .green)
            } else {
                Button {
                    model.add(book)
                } label: {
                    Label(failed(phase) ? "Retry" : "Add to iPod", systemImage: failed(phase) ? "arrow.clockwise" : "plus")
                        .font(.callout.weight(.medium))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(prominentOnDark ? Color.white.opacity(0.18) : Theme.accent.opacity(0.16)))
                        .foregroundStyle(prominentOnDark ? Color.white : Theme.accent)
                }
                .buttonStyle(.plain)
                .disabled(blocker != nil)
                .opacity(blocker != nil ? 0.5 : 1)
                .help(blocker?.reason ?? failureText(phase) ?? "Download, convert and copy this book to your iPod")
            }
        }
    }

    private func failed(_ phase: InstallPhase?) -> Bool { if case .failed = phase { true } else { false } }
    private func failureText(_ phase: InstallPhase?) -> String? { if case .failed(let m) = phase { m } else { nil } }
}

/// Phase label + bar for a book being put on the iPod.
struct InstallProgressView: View {
    var phase: InstallPhase
    var compact = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(phase.label)
                .font(compact ? .caption : .callout)
                .foregroundStyle(isFailed ? AnyShapeStyle(.red) : AnyShapeStyle(Theme.accent))
                .lineLimit(1)
            if let f = phase.fraction {
                ProgressBar(fraction: f, fill: Theme.accent, height: 4)
            } else if !isFailed {
                ProgressView().progressViewStyle(.linear).controlSize(.small)
            }
        }
    }

    private var isFailed: Bool { if case .failed = phase { true } else { false } }
}
