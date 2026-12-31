import IVoxCore
import SwiftUI

/// Drawn iPod shuffle 4th gen (mockup D): square aluminium body, clip tabs, white click ring.
/// Tinted with the case colour; nil keeps the app's teal.
struct IPodIllustration: View {
    var colour: IPodColour? = nil

    private var body1: (Color, Color) {
        colour?.bodyColours ?? (Color(red: 0.55, green: 0.86, blue: 0.80), Color(red: 0.24, green: 0.60, blue: 0.56))
    }

    var body: some View {
        GeometryReader { geo in
            let s = min(geo.size.width, geo.size.height)
            ZStack {
                // clip tabs peeking out above the body
                HStack(spacing: s * 0.08) {
                    RoundedRectangle(cornerRadius: s * 0.02).frame(width: s * 0.14, height: s * 0.08)
                    RoundedRectangle(cornerRadius: s * 0.02).frame(width: s * 0.14, height: s * 0.08)
                    Spacer()
                }
                .foregroundStyle(Color(white: 0.82))
                .padding(.leading, s * 0.12)
                .offset(y: -s * 0.44)

                RoundedRectangle(cornerRadius: s * 0.12, style: .continuous)
                    .fill(LinearGradient(colors: [body1.0, body1.1], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .overlay(RoundedRectangle(cornerRadius: s * 0.12, style: .continuous)
                        .strokeBorder(LinearGradient(colors: [.white.opacity(0.6), .black.opacity(0.15)], startPoint: .top, endPoint: .bottom), lineWidth: s * 0.012))
                    .frame(width: s * 0.86, height: s * 0.86)
                    .shadow(color: .black.opacity(0.35), radius: s * 0.06, y: s * 0.04)

                ClickWheel(size: s * 0.64, centre: body1)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .rotationEffect(.degrees(-4))
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityLabel(colour.map { "\($0.displayName) iPod shuffle" } ?? "iPod shuffle")
    }
}

private struct ClickWheel: View {
    var size: CGFloat
    var centre: (Color, Color)

    var body: some View {
        ZStack {
            Circle()
                .fill(LinearGradient(colors: [.white, Color(white: 0.86)], startPoint: .top, endPoint: .bottom))
                .shadow(color: .black.opacity(0.2), radius: size * 0.03, y: size * 0.02)
            Image(systemName: "plus").offset(y: -size * 0.36)
            Image(systemName: "minus").offset(y: size * 0.36)
            Image(systemName: "backward.end.alt.fill").offset(x: -size * 0.36)
            Image(systemName: "forward.end.alt.fill").offset(x: size * 0.36)
            Circle()
                .fill(LinearGradient(colors: [centre.0, centre.1], startPoint: .top, endPoint: .bottom))
                .frame(width: size * 0.38)
                .overlay(Image(systemName: "playpause.fill").font(.system(size: size * 0.13, weight: .bold)).foregroundStyle(.white))
        }
        .font(.system(size: size * 0.12, weight: .semibold))
        .foregroundStyle(Color(white: 0.45))
        .frame(width: size, height: size)
    }
}
