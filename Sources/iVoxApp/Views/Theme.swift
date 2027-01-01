import SwiftUI

/// App colours. The accent is the Mac's system accent (`Color.accentColor`); only the
/// Continue-listening hero keeps its own palette until it is redesigned.
enum Theme {
    /// Background of the Continue-listening hero only.
    static let heroGradient = LinearGradient(
        colors: [Color(red: 0.36, green: 0.13, blue: 0.22), Color(red: 0.55, green: 0.21, blue: 0.29)],
        startPoint: .leading, endPoint: .trailing)
    /// Progress colour on the Continue-listening hero only.
    static let progressFill = Color(red: 0.98, green: 0.80, blue: 0.55)

    /// Teal of the shuffle illustration (D · Device mockup); also marks finished books.
    static let shuffleTeal = Color(red: 0.36, green: 0.74, blue: 0.68)

    /// The system accent for text and symbols, pulled towards the text colour so light accents
    /// (yellow, green) stay readable on light backgrounds and dark ones on dark backgrounds.
    static let accentText = Color.accentColor.mix(with: .primary, by: 0.35)

    static func serif(_ style: Font.TextStyle, _ weight: Font.Weight = .regular) -> Font {
        .system(style, design: .serif).weight(weight)
    }
}
