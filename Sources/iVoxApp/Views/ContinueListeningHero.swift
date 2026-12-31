import IVoxCore
import SwiftUI

/// "Continue listening" banner for the most recently progressed book (mockup B).
struct ContinueListeningHero: View {
    @Environment(AppModel.self) private var model
    var book: ABSBook

    var body: some View {
        let p = model.progress[book.id]
        let fraction = min(1, max(0, p?.progress ?? 0))
        HStack(spacing: 30) {
            CoverImage(bookId: book.id, title: book.title, author: book.author, cornerRadius: 8)
                .frame(width: 168)
                .rotationEffect(.degrees(-2))
                .shadow(color: .black.opacity(0.45), radius: 14, x: 0, y: 10)

            VStack(alignment: .leading, spacing: 8) {
                Label("Continue listening", systemImage: "headphones")
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(Theme.progressFill)
                Text(book.title)
                    .font(.system(size: 30, weight: .regular, design: .serif))
                    .lineLimit(2)
                Text(book.author)
                    .font(Theme.serif(.title3))
                    .foregroundStyle(.white.opacity(0.75))
                Spacer().frame(height: 10)
                ProgressBar(fraction: fraction, fill: Theme.progressFill, track: .white.opacity(0.18), height: 5)
                    .frame(maxWidth: 360)
                HStack {
                    Text(chapterText(position: p?.currentTime ?? 0))
                    Spacer()
                    Text("\(Int((fraction * 100).rounded()))%").fontWeight(.semibold)
                }
                .font(.callout)
                .foregroundStyle(.white.opacity(0.85))
                .frame(maxWidth: 360)
                HStack(spacing: 10) {
                    AddToIPodButton(book: book, prominentOnDark: true)
                    Text(Format.bytes(model.estimatedSize(book))).font(.caption).foregroundStyle(.white.opacity(0.7))
                }
                .padding(.top, 6)
            }
            .foregroundStyle(.white)
            Spacer(minLength: 0)
        }
        .padding(28)
        .background {
            ZStack(alignment: .leading) {
                Theme.heroGradient
                // Rings centred on the cover (28 pt padding + half of the 168 pt cover).
                ForEach(0..<5) { i in
                    let d = 220 + CGFloat(i) * 70
                    Circle().strokeBorder(.white.opacity(0.06), lineWidth: 1)
                        .frame(width: d, height: d)
                        .offset(x: 28 + 84 - d / 2)
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: .black.opacity(0.12), radius: 8, y: 3)
    }

    private func chapterText(position: Double) -> String {
        if let detail = model.heroDetail, detail.id == book.id,
           let label = AppModel.chapterLabel(position: position, chapters: detail.chapters) { return label }
        return "\(Format.duration(max(0, book.duration - position))) left"
    }
}
