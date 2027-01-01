import AppKit
import IVoxCore
import SwiftUI

/// Pictures of the shuffle in its case colour, shipped in the `iVox_iVox.bundle` SwiftPM resource bundle
/// (`Resources/iPods/ipod-shuffle-4g-<colour>.png`).
@MainActor
enum DeviceArt {
    /// Looked up by hand rather than via `Bundle.module`, whose generated accessor crashes when the bundle is
    /// missing and only knows the .app root (where codesign won't allow it). Checked: Contents/Resources of the
    /// .app (scripts/make-app.sh copies it there), then next to the executable (`swift build` / `swift run`).
    static let bundle: Bundle? = {
        let name = "iVox_iVox.bundle"
        let places = [Bundle.main.resourceURL, Bundle.main.bundleURL, Bundle.main.executableURL?.deletingLastPathComponent()]
        return places.lazy.compactMap { $0.flatMap { Bundle(url: $0.appendingPathComponent(name)) } }.first
    }()

    private static var cache: [String: NSImage] = [:]
    private static var missing: Set<String> = []

    /// The picture for `colour` in that revision's shade (`ipod-shuffle-4g-2010-orange.png`), falling back to the
    /// generic picture (`ipod-shuffle-4g-orange.png`); nil when neither is bundled.
    static func image(_ colour: IPodColour, revision: ShuffleRevision? = nil) -> NSImage? {
        let names = (revision.map { ["ipod-shuffle-4g-\($0.rawValue)-\(colour.fileName)"] } ?? [])
            + ["ipod-shuffle-4g-\(colour.fileName)"]
        for file in names {
            if let img = cache[file] { return img }
            if missing.contains(file) { continue }
            let url = bundle?.url(forResource: file, withExtension: "png", subdirectory: "iPods")
                ?? bundle?.url(forResource: file, withExtension: "png")
            if let url, let img = NSImage(contentsOf: url) { cache[file] = img; return img }
            missing.insert(file)
        }
        return nil
    }
}

extension IPodColour {
    /// File-name form: "spacegray" for `.spaceGray`.
    var fileName: String { rawValue.lowercased() }

    var displayName: String {
        switch self {
        case .spaceGray: "Space Gray"
        default: rawValue.prefix(1).uppercased() + rawValue.dropFirst()
        }
    }

    /// Light → dark aluminium gradient for the drawn fallback.
    var bodyColours: (Color, Color) {
        func c(_ r: Double, _ g: Double, _ b: Double) -> Color { Color(red: r, green: g, blue: b) }
        return switch self {
        case .silver: (c(0.90, 0.91, 0.92), c(0.64, 0.66, 0.68))
        case .pink: (c(0.98, 0.60, 0.74), c(0.82, 0.32, 0.52))
        case .orange: (c(1.00, 0.66, 0.32), c(0.90, 0.42, 0.12))
        case .green: (c(0.66, 0.86, 0.40), c(0.38, 0.64, 0.20))
        case .blue: (c(0.44, 0.74, 0.96), c(0.16, 0.48, 0.80))
        case .yellow: (c(0.99, 0.90, 0.42), c(0.90, 0.70, 0.14))
        case .purple: (c(0.74, 0.58, 0.92), c(0.48, 0.32, 0.74))
        case .slate: (c(0.46, 0.48, 0.52), c(0.22, 0.23, 0.26))
        case .red: (c(0.94, 0.28, 0.30), c(0.70, 0.08, 0.12))
        case .spaceGray: (c(0.54, 0.55, 0.58), c(0.27, 0.28, 0.30))
        case .gold: (c(0.96, 0.87, 0.72), c(0.80, 0.66, 0.46))
        }
    }

    /// Accent for capacity bars and card tints.
    var tint: Color { bodyColours.1 }
}

extension DeviceIdentity {
    /// "4th generation, Late 2012" from "iPod shuffle (4th generation, Late 2012)"; nil when not in that form.
    var generation: String? {
        guard let open = modelName.firstIndex(of: "("), let close = modelName.lastIndex(of: ")"), open < close else { return nil }
        return String(modelName[modelName.index(after: open)..<close])
    }
}

/// The connected shuffle: its photo in the case colour when bundled, otherwise the drawn illustration tinted
/// to match. `colour == nil` (no iPod known) draws the app's teal shuffle.
struct DeviceArtwork: View {
    var colour: IPodColour?
    var revision: ShuffleRevision? = nil

    var body: some View {
        if let colour, let image = DeviceArt.image(colour, revision: revision) {
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .accessibilityLabel("\(colour.displayName) iPod shuffle")
        } else {
            IPodIllustration(colour: colour)
        }
    }
}
