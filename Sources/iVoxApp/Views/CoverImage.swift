import IVoxCore
import SwiftUI

/// A book cover from ABS, or a generated one (title on a colour derived from the id) while loading / when missing.
struct CoverImage: View {
    @Environment(AppModel.self) private var model
    var bookId: String
    var title: String
    var author: String
    var cornerRadius: CGFloat = 6
    @ViewState private var image: NSImage?

    var body: some View {
        ZStack {
            if let image = image ?? model.coverCache.cached(bookId) {
                Image(nsImage: image).resizable().scaledToFill()
            } else {
                placeholder
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).strokeBorder(.primary.opacity(0.08)))
        .task(id: bookId) {
            if model.demoMode { return }
            image = await model.coverCache.image(for: bookId)
        }
        .accessibilityHidden(true)
    }

    private var placeholder: some View {
        let seed = bookId.unicodeScalars.reduce(UInt64(1469598103934665603)) { ($0 ^ UInt64($1.value)) &* 1099511628211 }
        let hue = (Double(seed % 10_000) * 0.618034).truncatingRemainder(dividingBy: 1)
        return GeometryReader { geo in
            let w = geo.size.width
            ZStack {
                LinearGradient(colors: [Color(hue: hue, saturation: 0.45, brightness: 0.55),
                                        Color(hue: (hue + 0.08).truncatingRemainder(dividingBy: 1), saturation: 0.55, brightness: 0.32)],
                               startPoint: .top, endPoint: .bottom)
                Circle()
                    .fill(Color(hue: (hue + 0.12).truncatingRemainder(dividingBy: 1), saturation: 0.55, brightness: 0.95).opacity(0.85))
                    .frame(width: w * 0.36)
                    .offset(y: w * 0.12)
                VStack(spacing: w * 0.03) {
                    Text(title)
                        .font(.system(size: max(8, w * 0.11), weight: .bold, design: .serif))
                        .multilineTextAlignment(.center)
                        .lineLimit(3)
                        .minimumScaleFactor(0.6)
                    Spacer()
                    Text(author.uppercased())
                        .font(.system(size: max(6, w * 0.05), weight: .semibold))
                        .tracking(1)
                        .lineLimit(1)
                        .padding(.bottom, w * 0.11)   // leave room for the status badge in the corner
                }
                .foregroundStyle(.white)
                .padding(w * 0.08)
                .shadow(color: .black.opacity(0.3), radius: 2, y: 1)
            }
        }
    }
}
