import SwiftUI

/// Bottom strip of the library (mockup B): server status left, iPod free space right.
struct LibraryStatusBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack {
            StatusDot(text: "Audiobookshelf", color: serverColor)
            Spacer()
            if let d = model.device {
                Text("\(d.name) · \(Format.bytes(d.freeBytes)) free")
            } else {
                Text("No iPod connected")
            }
        }
        .font(.callout)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 20)
        .padding(.vertical, 7)
        .background(.bar)
        .overlay(alignment: .top) { Divider() }
    }

    private var serverColor: Color {
        switch model.auth {
        case .signedIn: .green
        case .unreachable, .needsSignIn: .orange
        default: .secondary
        }
    }
}
