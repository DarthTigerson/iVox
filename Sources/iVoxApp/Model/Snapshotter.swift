import AppKit
import IVoxCore
import SwiftUI

/// `IVOX_SNAPSHOT=<folder>`: visits every screen, has the window draw itself into `<folder>/<screen>.png`
/// (no Screen Recording permission needed, unlike `screencapture`), then quits. Dev/QA aid only.
/// Add `IVOX_SNAPSHOT_DARK=1` for Dark Mode.
@MainActor
enum Snapshotter {
    /// `extra` views go through ImageRenderer (pure SwiftUI only); `windows` are hosted in a real window and
    /// drawn with AppKit, which renders native controls (toggles, pickers) that ImageRenderer can't.
    static func run(model: AppModel, to dir: URL, extra: [(String, AnyView)] = [], windows: [(String, AnyView)] = []) async {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        // `IVOX_SNAPSHOT_DARK=1`: render in Dark Mode regardless of the system setting.
        if ProcessInfo.processInfo.environment["IVOX_SNAPSHOT_DARK"] == "1" { NSApp.appearance = NSAppearance(named: .darkAqua) }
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
        await captureHeroStates(model: model, to: dir)
        // Detail pages: the first series stack on the shelf, a collection and an author.
        var details: [(String, LibraryDetail)] = []
        if let series = Shelf.items(model.books, progress: model.progress, filter: .all).lazy.compactMap(\.seriesName).first {
            details.append(("series", .series(series)))
        }
        if let c = model.collections.first { details.append(("collection", .collection(c.id))) }
        if let a = Browse.groups(model.books, by: .author).max(by: { $0.books.count < $1.books.count }) {
            details.append(("author", .author(a.name)))
        }
        // An author without series (a bio, no series row) and the narrator with the most books.
        if let a = Browse.groups(model.books, by: .author).first(where: { g in g.books.allSatisfy(\.series.isEmpty) }) {
            details.append(("author-standalone", .author(a.name)))
        }
        if let n = Browse.groups(model.books, by: .narrator).max(by: { $0.books.count < $1.books.count }) {
            details.append(("narrator", .narrator(n.name)))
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

    /// The Continue-listening hero in each iPod state (`hero-<state>.png`), put on by editing the demo model
    /// and restored afterwards.
    static func captureHeroStates(model: AppModel, to dir: URL) async {
        guard let hero = model.continueListening, let saved = model.device else { return }
        let savedInstalls = model.installs
        let server = model.progress[hero.id]?.currentTime ?? 0
        var missing = saved
        missing.books.removeAll { $0.libraryItemId == hero.id }
        var low = missing
        low.freeBytes = 180_000_000
        var behind = saved
        behind.positions[hero.id] = server - 4 * 60
        var ahead = saved
        ahead.positions[hero.id] = server + 8 * 60
        let states: [(String, DeviceStatus?, InstallPhase?)] = [
            ("synced", saved, nil), ("missing", missing, nil), ("behind", behind, nil), ("ahead", ahead, nil),
            ("adding", missing, .preparing(0.55)), ("disconnected", nil, nil), ("low-space", low, nil),
        ]
        for (name, device, phase) in states {
            model.device = device
            model.installs = savedInstalls
            model.installs[hero.id] = phase
            try? await Task.sleep(for: .seconds(1))
            captureMainWindow(to: dir.appendingPathComponent("hero-\(name).png"))
        }
        model.device = saved
        model.installs = savedInstalls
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
