import AppKit
import IVoxCore
import SwiftUI

/// `IVOX_SNAPSHOT=<folder>`: visits every screen, has the window draw itself into `<folder>/<screen>.png`
/// (no Screen Recording permission needed, unlike `screencapture`), then quits. Dev/QA aid only.
@MainActor
enum Snapshotter {
    /// `extra` views go through ImageRenderer (pure SwiftUI only); `windows` are hosted in a real window and
    /// drawn with AppKit, which renders native controls (toggles, pickers) that ImageRenderer can't.
    static func run(model: AppModel, to dir: URL, extra: [(String, AnyView)] = [], windows: [(String, AnyView)] = []) async {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? await Task.sleep(for: .seconds(2))
        for screen in Screen.allCases {
            model.selection = screen
            try? await Task.sleep(for: .seconds(1.5))
            captureMainWindow(to: dir.appendingPathComponent("\(screen.rawValue).png"))
        }
        // A series page (the first stack on the shelf).
        if let series = Shelf.items(model.books, progress: model.progress, filter: .all).lazy.compactMap(\.seriesName).first {
            model.openSeries(series)
            try? await Task.sleep(for: .seconds(1.5))
            captureMainWindow(to: dir.appendingPathComponent("series.png"))
            model.librarySeries = nil
        }
        for (name, view) in extra {
            let r = ImageRenderer(content: view)
            r.scale = 2
            if let img = r.nsImage, let tiff = img.tiffRepresentation,
               let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
                try? png.write(to: dir.appendingPathComponent("\(name).png"))
            }
        }
        // The "Fill my shuffle" plan sheet, hosted on its own.
        let fill = ("fill-plan", AnyView(FillPlanSheet(plan: model.fillPlan(), onConfirm: {}).environment(model)))
        for (name, view) in windows + (model.device == nil ? [] : [fill]) {
            let window = NSWindow(contentViewController: NSHostingController(rootView: view))
            window.title = name.capitalized
            window.styleMask.remove(.resizable)
            window.orderFront(nil)
            try? await Task.sleep(for: .seconds(1))
            capture(window, to: dir.appendingPathComponent("\(name).png"))
            window.close()
        }
        NSApp.terminate(nil)
    }

    static func captureMainWindow(to url: URL) {
        guard let window = NSApp.windows.first(where: { $0.isVisible && $0.identifier?.rawValue.hasPrefix("main") == true })
                ?? NSApp.windows.first(where: { $0.isVisible && $0.canBecomeMain })
              else { return }
        capture(window, to: url)
    }

    static func capture(_ window: NSWindow, to url: URL) {
        guard let view = window.contentView?.superview ?? window.contentView,
              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
    }
}
