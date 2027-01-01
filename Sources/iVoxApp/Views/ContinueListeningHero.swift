import CoreImage
import IVoxCore
import SwiftUI

/// "Continue listening" banner (design/hero-v3, V3 · Side column), one page per book in progress, most recently
/// listened first. With two or more books it pages: trackpad swipe, hover chevrons, page dots, ← → keys.
struct ContinueListeningHero: View {
    @Environment(AppModel.self) private var model
    var books: [ABSBook]
    @ViewState private var page: String?
    @ViewState private var hovering = false
    @FocusState private var focused: Bool

    static let cornerRadius: CGFloat = 20

    var body: some View {
        let current = page.flatMap { id in books.firstIndex { $0.id == id } } ?? 0
        let shape = RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)
        ScrollView(.horizontal) {
            HStack(spacing: 0) {
                ForEach(books, id: \.id) { book in
                    HeroPage(book: book)
                        .containerRelativeFrame(.horizontal)
                        .id(book.id)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $page)
        .scrollIndicators(.never)
        .scrollDisabled(books.count < 2)
        .clipShape(shape)
        .overlay(shape.strokeBorder(.white.opacity(0.09)).allowsHitTesting(false))
        .overlay { if books.count > 1 { pager(current: current) } }
        .shadow(color: .black.opacity(0.2), radius: 11, y: 7)
        .environment(\.colorScheme, .dark)
        .onHover { h in withAnimation(.easeOut(duration: 0.18)) { hovering = h } }
        .focusable(books.count > 1)
        .focusEffectDisabled()
        .focused($focused)
        .onKeyPress(.leftArrow) { go(current - 1) ? .handled : .ignored }
        .onKeyPress(.rightArrow) { go(current + 1) ? .handled : .ignored }
        .onChange(of: books.map(\.id)) { _, ids in
            if let p = page, !ids.contains(p) { page = ids.first }
        }
        .task(id: books.indices.contains(current) ? books[current].id : nil) {
            guard books.indices.contains(current) else { return }
            await model.loadHeroDetail(books[current].id)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Continue listening")
        .accessibilityValue(books.count > 1 ? "Book \(current + 1) of \(books.count)" : "")
        .accessibilityScrollAction { edge in
            switch edge {
            case .leading: _ = go(current + 1)
            case .trailing: _ = go(current - 1)
            default: break
            }
        }
    }

    /// Moves to page `index`; false when there's no such page.
    private func go(_ index: Int) -> Bool {
        guard books.indices.contains(index) else { return false }
        withAnimation(.smooth(duration: 0.35)) { page = books[index].id }
        return true
    }

    private func pager(current: Int) -> some View {
        let show = hovering || focused || model.snapshotDirectory != nil
        return ZStack {
            HStack {
                chevron("chevron.left", label: "Previous book", enabled: current > 0) { _ = go(current - 1) }
                Spacer()
                chevron("chevron.right", label: "Next book", enabled: current < books.count - 1) { _ = go(current + 1) }
            }
            .padding(.horizontal, 8)
            .opacity(show ? 1 : 0)
            VStack {
                Spacer()
                HStack(spacing: 6) {
                    ForEach(books.indices, id: \.self) { i in
                        Button { _ = go(i) } label: {
                            Capsule().fill(.white.opacity(i == current ? 0.95 : 0.35))
                                .frame(width: i == current ? 16 : 6, height: 6)
                                .contentShape(Rectangle().inset(by: -4))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Book \(i + 1): \(books[i].title)")
                    }
                }
                .padding(.bottom, 11)
            }
        }
    }

    private func chevron(_ symbol: String, label: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(.ultraThinMaterial, in: Circle())
                .background(Circle().fill(.white.opacity(0.12)))
                .overlay(Circle().strokeBorder(.white.opacity(0.22), lineWidth: 0.7))
                .shadow(color: .black.opacity(0.25), radius: 3, y: 1)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .opacity(enabled ? 1 : 0)
        .allowsHitTesting(enabled)
        .accessibilityLabel(label)
        .accessibilityHidden(!enabled)
        .help(label)
    }
}

/// One book's page of the hero: the cover over a blown-out blur of itself, the book's progress, and a slim
/// column on the right with the connected iPod, whether this book is on it, and the one thing to do about that.
private struct HeroPage: View {
    @Environment(AppModel.self) private var model
    var book: ABSBook
    @ViewState private var cover: NSImage?

    static let coverSize: CGFloat = 170
    static let padding: CGFloat = 30
    static let gap: CGFloat = 30
    static let sub = Color.white.opacity(0.83)

    var body: some View {
        let p = model.progress[book.id]
        let fraction = min(1, max(0, p?.progress ?? 0))
        let image = cover ?? model.coverCache.cached(book.id)
        HStack(alignment: .top, spacing: Self.gap) {
            sharpCover(image)
            details(position: p?.currentTime ?? 0, fraction: fraction)
            HeroPodColumn(book: book)
        }
        .padding(Self.padding)
        .foregroundStyle(.white)
        .background { HeroBackdrop(image: image.flatMap { BlurredCover.image(for: book.id, from: $0) }) }
        .task(id: book.id) {
            if model.demoMode { return }
            cover = await model.coverCache.image(for: book.id)
        }
    }

    @ViewBuilder
    private func sharpCover(_ image: NSImage?) -> some View {
        let shape = RoundedRectangle(cornerRadius: Self.coverSize * 0.055, style: .continuous)
        Group {
            if let image {
                Image(nsImage: image).resizable().interpolation(.high).scaledToFill()
                    .frame(width: Self.coverSize, height: Self.coverSize)
                    .clipShape(shape)
            } else {
                CoverImage(bookId: book.id, title: book.title, author: book.author, cornerRadius: Self.coverSize * 0.055)
            }
        }
        .frame(width: Self.coverSize, height: Self.coverSize)
        .overlay(shape.strokeBorder(.white.opacity(0.14)))
        .shadow(color: .black.opacity(0.22), radius: 2.5, y: 3)
        .shadow(color: .black.opacity(0.45), radius: 11, y: 10)
        .accessibilityHidden(true)
    }

    private func details(position: Double, fraction: Double) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Label("Continue listening", systemImage: "headphones")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white.opacity(0.89))
            Text(book.title)
                .font(.system(size: 31, weight: .medium, design: .serif))
                .kerning(-0.7)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .padding(.top, 13)
                .padding(.bottom, 5)
            Text(book.author)
                .font(.system(size: 17))
                .foregroundStyle(Self.sub)
                .lineLimit(1)
            Spacer(minLength: 22)
            VStack(spacing: 8) {
                ProgressBar(fraction: fraction, fill: .accentColor, track: .white.opacity(0.26), height: 5)
                HStack {
                    Text(chapterText(position: position)).foregroundStyle(Self.sub)
                    Spacer()
                    Text("\(Int((fraction * 100).rounded()))%").fontWeight(.semibold)
                }
                .font(.system(size: 12.5, weight: .medium))
                .monospacedDigit()
            }
            .frame(maxWidth: 470)
        }
        .frame(maxWidth: .infinity, minHeight: Self.coverSize, alignment: .leading)
    }

    private func chapterText(position: Double) -> String {
        if let detail = model.heroDetails[book.id],
           let label = AppModel.chapterLabel(position: position, chapters: detail.chapters) { return label }
        return "\(Format.duration(max(0, book.duration - position))) left"
    }
}

// MARK: - Background

/// The cover blurred once with Core Image at low resolution, by book id: cheaper than a live `.blur` on every
/// hero page while the carousel scrolls, and it also shows in `IVOX_SNAPSHOT` renders.
@MainActor
enum BlurredCover {
    private static var cache: [String: NSImage] = [:]
    private static let context = CIContext(options: [.cacheIntermediates: false])

    static func image(for id: String, from source: NSImage) -> NSImage? {
        if let img = cache[id] { return img }
        guard let cg = source.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        let side: CGFloat = 160
        let input = CIImage(cgImage: cg)
        let scale = side / max(input.extent.width, input.extent.height, 1)
        let small = input.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let blurred = small.clampedToExtent()
            .applyingGaussianBlur(sigma: 7)
            .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 1.6, kCIInputBrightnessKey: 0.06])
            .cropped(to: small.extent)
        guard let out = context.createCGImage(blurred, from: small.extent) else { return nil }
        let img = NSImage(cgImage: out, size: NSSize(width: out.width, height: out.height))
        if cache.count > 40 { cache.removeAll() }
        cache[id] = img
        return img
    }
}

/// The blurred cover enlarged under a dark scrim; a dark neutral gradient without a cover.
private struct HeroBackdrop: View {
    var image: NSImage?
    private static let ink = Color(red: 0.06, green: 0.04, blue: 0.10)

    var body: some View {
        GeometryReader { geo in
            ZStack {
                LinearGradient(colors: [Color(white: 0.19), Color(white: 0.10)], startPoint: .topLeading, endPoint: .bottomTrailing)
                if let image {
                    Image(nsImage: image)
                        .resizable()
                        .interpolation(.medium)
                        .scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .scaleEffect(1.35)
                }
                LinearGradient(stops: [.init(color: Self.ink.opacity(0.2), location: 0),
                                       .init(color: Self.ink.opacity(0.62), location: 0.30),
                                       .init(color: Self.ink.opacity(0.70), location: 0.52),
                                       .init(color: Self.ink.opacity(0.33), location: 0.91)],
                               startPoint: .leading, endPoint: .trailing)
                LinearGradient(stops: [.init(color: Self.ink.opacity(0.07), location: 0.28),
                                       .init(color: Self.ink.opacity(0.40), location: 1)],
                               startPoint: .top, endPoint: .bottom)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - iPod column

/// Where the hero book stands with the iPod.
enum HeroPodState: Equatable {
    case disconnected
    case missing
    case lowSpace(needed: Int64, free: Int64)
    case adding(InstallPhase)
    case failed(String)
    case synced
    /// Seconds the iPod's position trails the server's.
    case behind(Double)
    /// Seconds the iPod's position is past the server's.
    case ahead(Double)

    /// Positions closer than this count as in sync (the iPod's bookmarks are per chapter file and round a little).
    static let tolerance: Double = 60

    @MainActor
    static func of(_ book: ABSBook, in model: AppModel) -> HeroPodState {
        guard let device = model.device else { return .disconnected }
        let phase = model.installs[book.id]
        if let phase, phase.isActive { return .adding(phase) }
        if device.contains(book.id) {
            guard let ipod = device.positions[book.id], let server = model.progress[book.id]?.currentTime else { return .synced }
            let diff = ipod - server
            if diff >= tolerance { return .ahead(diff) }
            if diff <= -tolerance { return .behind(-diff) }
            return .synced
        }
        if case .failed(let message) = phase { return .failed(message) }
        let free = device.freeBytes - model.reservedBytes
        let needed = model.estimatedSize(book)
        if needed > free { return .lowSpace(needed: needed, free: max(0, free)) }
        return .missing
    }
}

/// The slim right-hand column: the iPod in its colour, name and free space, then status, then the action.
/// The status line and the action slot have fixed heights so switching state never resizes the hero.
private struct HeroPodColumn: View {
    @Environment(AppModel.self) private var model
    var book: ABSBook
    @ViewState private var showConnectHelp = false

    private static let width: CGFloat = 215
    private static let actionHeight: CGFloat = 34
    private static let signal = Color.accentColor.mix(with: .white, by: 0.28)
    private static let warning = Color(red: 1, green: 0.77, blue: 0.43)

    var body: some View {
        let state = HeroPodState.of(book, in: model)
        HStack(spacing: 0) {
            Rectangle().fill(.white.opacity(0.21)).frame(width: 1)
            VStack(spacing: 0) {
                if state == .disconnected {
                    // No picture and no model name: iVox can drive more than one kind of iPod.
                    Text("No iPod connected")
                        .font(.system(size: 14, weight: .semibold))
                        .lineLimit(1)
                    Text("Plug one in to add this book")
                        .font(.system(size: 12))
                        .foregroundStyle(HeroPage.sub)
                        .padding(.top, 2)
                        .padding(.bottom, 14)
                } else {
                    DeviceArtwork(colour: model.deviceColour, revision: model.deviceRevision)
                        .frame(width: 64, height: 64)
                        .shadow(color: .black.opacity(0.22), radius: 1.5, y: 1)
                        .padding(.top, -6)
                        .padding(.bottom, 4)
                        .help(model.deviceModelLabel ?? "iPod")
                    Text(model.device?.name ?? AppModel.deviceName)
                        .font(.system(size: 14, weight: .semibold))
                        .lineLimit(1)
                    Text(spaceText)
                        .font(.system(size: 12))
                        .foregroundStyle(HeroPage.sub)
                        .monospacedDigit()
                        .padding(.top, 1)
                    status(state)
                        .frame(height: 16)
                        .padding(.top, 10)
                        .padding(.bottom, 11)
                }
                action(state)
                    .frame(height: Self.actionHeight)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.leading, HeroPage.gap)
        }
        .frame(width: Self.width + HeroPage.gap + 1)
        .frame(maxHeight: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("iPod status and actions")
    }

    private var spaceText: String {
        guard let device = model.device else { return "" }
        return "\(Format.bytes(device.freeBytes)) free of \(Format.bytes(device.totalBytes))"
    }

    // MARK: Status

    private func status(_ state: HeroPodState) -> some View {
        let (text, symbol, tint): (String, String, Color) = switch state {
        case .disconnected: ("iPod disconnected", "cable.connector.slash", .white)
        case .missing: ("Not on iPod", "circle.dashed", Self.signal)
        case .lowSpace: ("Low space on iPod", "exclamationmark.triangle", Self.warning)
        case .adding(let phase): (Self.stage(phase), "square.and.arrow.down", Self.signal)
        case .failed: ("Couldn’t add to iPod", "exclamationmark.circle", Self.warning)
        case .synced: ("In sync", "checkmark.circle", Self.signal)
        case .behind(let s): ("iPod is \(Format.listened(s)) behind", "arrow.triangle.2.circlepath", Self.signal)
        case .ahead(let s): ("iPod is \(Format.listened(s)) ahead", "arrow.triangle.2.circlepath", Self.signal)
        }
        return HStack(spacing: 6) {
            Image(systemName: symbol).foregroundStyle(tint).fontWeight(.semibold)
            Text(text).lineLimit(1)
        }
        .font(.system(size: 12, weight: .medium))
        .help(note(state))
    }

    private static func stage(_ phase: InstallPhase) -> String {
        switch phase {
        case .queued: "Waiting to add"
        case .downloading: "Downloading"
        case .preparing: "Converting for iPod"
        case .copying: "Copying to iPod"
        case .failed: "Couldn’t add to iPod"
        }
    }

    private func note(_ state: HeroPodState) -> String {
        switch state {
        case .disconnected: "Connect your iPod to add this book."
        case .missing: "This book fits on your iPod."
        case .lowSpace(let needed, let free):
            "Free up \(Format.bytes(needed - free)) to add this \(Format.bytes(needed)) book."
        case .adding: "Keep your iPod connected until the transfer finishes."
        case .failed(let message): message
        case .synced: "Your listening position matches Audiobookshelf."
        case .behind: "Sync to use your Audiobookshelf position on the iPod."
        case .ahead: "Sync to update your position in Audiobookshelf."
        }
    }

    // MARK: Action

    @ViewBuilder
    private func action(_ state: HeroPodState) -> some View {
        switch state {
        case .missing:
            let blocker = model.addBlocker(for: book)
            HeroButton(primary: true, help: blocker?.reason ?? "Download, convert and copy this book to your iPod") {
                model.add(book)
            } label: {
                Image(systemName: "plus").fontWeight(.bold)
                Text("Add to iPod")
                Text("· \(Format.bytes(model.estimatedSize(book)))")
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.91))
            }
            .disabled(blocker != nil)
        case .failed:
            HeroButton(primary: true, help: note(state)) { model.add(book) } label: {
                Image(systemName: "arrow.clockwise").fontWeight(.bold)
                Text("Retry")
            }
            .disabled(model.addBlocker(for: book) != nil)
        case .synced:
            HeroButton(primary: false, help: "Show the books on your iPod") { model.selection = .onIPod } label: {
                Text("iPod details")
            }
        case .behind, .ahead:
            let behind = if case .behind = state { true } else { false }
            HeroButton(primary: true, help: model.syncBlockedReason ?? note(state)) {
                Task { await model.syncNow() }
            } label: {
                Image(systemName: "arrow.triangle.2.circlepath").fontWeight(.bold)
                Text(model.syncing ? "Syncing…" : behind ? "Update iPod" : "Update library")
            }
            .disabled(!model.canSync)
        case .adding(let phase):
            HeroTransferBar(phase: phase, canCancel: phase != .copying, alwaysShowClose: model.snapshotDirectory != nil) {
                model.cancelInstall(book.id)
            }
        case .disconnected:
            HeroButton(primary: false, help: note(state)) { showConnectHelp = true } label: {
                Text("How to connect")
            }
            .popover(isPresented: $showConnectHelp, arrowEdge: .bottom) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Connect your iPod").font(.headline)
                    Text("Plug your iPod into this Mac with its USB cable. iVox finds it as soon as it appears in Finder, syncs your listening and lets you add this book.")
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(16)
                .frame(width: 280)
            }
        case .lowSpace:
            HeroButton(primary: false, help: note(state)) { model.selection = .onIPod } label: {
                Text("View storage")
            }
        }
    }
}

/// Capsule button of the hero column: accent for the thing to do, translucent white for "look at this".
private struct HeroButton<Label: View>: View {
    var primary: Bool
    var help: String
    var action: () -> Void
    @ViewBuilder var label: Label
    @Environment(\.isEnabled) private var isEnabled
    @ViewState private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) { label }
                .font(.system(size: 13, weight: .semibold))
                .lineLimit(1)
                .padding(.horizontal, 16)
                .frame(height: 34)
                .background {
                    Capsule()
                        .fill(primary ? AnyShapeStyle(Color.accentColor.mix(with: .black, by: 0.18))
                                      : AnyShapeStyle(Color.white.opacity(hovering && isEnabled ? 0.18 : 0.12)))
                        .overlay(Capsule().fill(.white.opacity(primary && hovering && isEnabled ? 0.08 : 0)))
                        .overlay(Capsule().inset(by: 0.35).stroke(.white.opacity(0.2), lineWidth: 0.7))
                        .shadow(color: .black.opacity(primary ? 0.2 : 0), radius: 2, y: 2)
                }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
        .opacity(isEnabled ? 1 : 0.5)
        .onHover { hovering = $0 }
        .help(help)
    }
}

/// Transfer progress in the action slot. Hovering shows a small close button on the end of the bar that
/// cancels the add (not offered while copying, which can't be interrupted safely).
private struct HeroTransferBar: View {
    var phase: InstallPhase
    var canCancel: Bool
    /// Snapshot renders can't hover, so they show the close button.
    var alwaysShowClose = false
    var cancel: () -> Void
    @ViewState private var hovering = false

    var body: some View {
        HStack(spacing: 10) {
            Group {
                if let f = phase.fraction {
                    ProgressBar(fraction: f, fill: .accentColor, track: .white.opacity(0.26), height: 6)
                } else {
                    ProgressView().progressViewStyle(.linear).controlSize(.small).tint(.accentColor)
                }
            }
            .overlay(alignment: .trailing) {
                if (hovering || alwaysShowClose) && canCancel {
                    Button(action: cancel) {
                        Image(systemName: "xmark")
                            .font(.system(size: 8, weight: .heavy))
                            .foregroundStyle(.black.opacity(0.75))
                            .frame(width: 18, height: 18)
                            .background(Circle().fill(.white))
                            .shadow(color: .black.opacity(0.3), radius: 2, y: 1)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .offset(x: 6)
                    .help("Cancel adding this book")
                    .transition(.opacity.combined(with: .scale(scale: 0.6)))
                }
            }
            Text(phase.fraction.map { "\(Int(($0 * 100).rounded()))%" } ?? "")
                .font(.system(size: 12, weight: .semibold))
                .monospacedDigit()
                .frame(width: 32, alignment: .trailing)
        }
        .frame(width: 150)
        .frame(maxHeight: .infinity)
        .contentShape(Rectangle())
        .onHover { h in withAnimation(.easeOut(duration: 0.15)) { hovering = h } }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(phase.label)
        .accessibilityAction(named: "Cancel") { if canCancel { cancel() } }
    }
}
