import AppKit
import SwiftUI

/// Colours from the B · Bookshelf mockup: a warm rose accent and a burgundy hero.
enum Theme {
    static let accent = Color(nsColor: NSColor(name: "ivoxAccent") { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 0.95, green: 0.60, blue: 0.54, alpha: 1)
            : NSColor(srgbRed: 0.71, green: 0.28, blue: 0.35, alpha: 1)
    })

    static let heroGradient = LinearGradient(
        colors: [Color(red: 0.36, green: 0.13, blue: 0.22), Color(red: 0.55, green: 0.21, blue: 0.29)],
        startPoint: .leading, endPoint: .trailing)

    /// Teal of the shuffle illustration (D · Device mockup).
    static let shuffleTeal = Color(red: 0.36, green: 0.74, blue: 0.68)
    static let progressFill = Color(red: 0.98, green: 0.80, blue: 0.55)

    static func serif(_ style: Font.TextStyle, _ weight: Font.Weight = .regular) -> Font {
        .system(style, design: .serif).weight(weight)
    }
}

/// Large serif page title used at the top of each screen (mockup headers).
struct PageHeader<Trailing: View>: View {
    var title: String
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.system(size: 28, weight: .semibold, design: .serif))
            Spacer()
            trailing()
        }
    }
}

extension PageHeader where Trailing == EmptyView {
    init(title: String) { self.init(title: title) { EmptyView() } }
}
