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
        // Each Library scope (the scope is @AppStorage, so restore the user's value afterwards).
        model.selection = .library
        let scopeKey = "libraryScope"
        let savedScope = UserDefaults.standard.object(forKey: scopeKey)
        for scope in LibraryScope.allCases where scope != .all {
            UserDefaults.standard.set(scope.rawValue, forKey: scopeKey)
            try? await Task.sleep(for: .seconds(1.5))
            captureMainWindow(to: dir.appendingPathComponent("library-\(scope.rawValue).png"))
        }
        if let savedScope { UserDefaults.standard.set(savedScope, forKey: scopeKey) } else { UserDefaults.standard.removeObject(forKey: scopeKey) }
        // Detail pages: the first series stack on the shelf, a collection and an author.
        var details: [(String, LibraryDetail)] = []
        if let series = Shelf.items(model.books, progress: model.progress, filter: .all).lazy.compactMap(\.seriesName).first {
            details.append(("series", .series(series)))
        }
        if let c = model.collections.first { details.append(("collection", .collection(c.id))) }
        if let a = Browse.groups(model.books, by: .author).max(by: { $0.books.count < $1.books.count }) {
            details.append(("author", .author(a.name)))
        }
        for (name, detail) in details {
            model.openDetail(detail)
            try? await Task.sleep(for: .seconds(1.5))
            captureMainWindow(to: dir.appendingPathComponent("\(name).png"))
        }
        model.libraryDetail = nil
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
