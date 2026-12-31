import AppKit
import SwiftUI

/// `IVOX_SNAPSHOT=<folder>`: visits every screen, has the window draw itself into `<folder>/<screen>.png`
/// (no Screen Recording permission needed, unlike `screencapture`), then quits. Dev/QA aid only.
@MainActor
enum Snapshotter {
    static func run(model: AppModel, to dir: URL, extra: [(String, AnyView)] = []) async {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? await Task.sleep(for: .seconds(2))
        for screen in Screen.allCases {
            model.selection = screen
            try? await Task.sleep(for: .seconds(1.5))
            captureMainWindow(to: dir.appendingPathComponent("\(screen.rawValue).png"))
        }
        for (name, view) in extra {
            let r = ImageRenderer(content: view)
            r.scale = 2
            if let img = r.nsImage, let tiff = img.tiffRepresentation,
               let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
                try? png.write(to: dir.appendingPathComponent("\(name).png"))
            }
        }
        NSApp.terminate(nil)
    }

    static func captureMainWindow(to url: URL) {
        guard let window = NSApp.windows.first(where: { $0.isVisible && $0.identifier?.rawValue.hasPrefix("main") == true })
                ?? NSApp.windows.first(where: { $0.isVisible && $0.canBecomeMain }),
              let view = window.contentView?.superview ?? window.contentView,
              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
    }
}
