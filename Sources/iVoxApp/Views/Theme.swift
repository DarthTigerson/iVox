import SwiftUI

/// App colours. The accent is the Mac's system accent (`Color.accentColor`).
enum Theme {
    /// Teal of the shuffle illustration (D · Device mockup); also marks finished books.
    static let shuffleTeal = Color(red: 0.36, green: 0.74, blue: 0.68)

    /// The system accent for text and symbols, pulled towards the text colour so light accents
    /// (yellow, green) stay readable on light backgrounds and dark ones on dark backgrounds.
    static let accentText = Color.accentColor.mix(with: .primary, by: 0.35)

    static func serif(_ style: Font.TextStyle, _ weight: Font.Weight = .regular) -> Font {
        .system(style, design: .serif).weight(weight)
    }
}
