import AppKit
import SwiftUI

@main
struct IVoxApp: App {
    @NSApplicationDelegateAdaptor private var appDelegate: AppDelegate
    @ViewState private var model = AppModel()

    init() {
        // Explicit even for the default: the bare binary (not the .app) needs .regular for a Dock icon and a key window.
        // "Show in Dock" off → .accessory (menu bar only); the MenuBarExtra below is always present.
        NSApplication.shared.setActivationPolicy(AppSettings.showInDock() ? .regular : .accessory)
    }

    var body: some Scene {
        Window("iVox", id: "main") {
            RootView()
                .environment(model)
                .task { appDelegate.model = model; await model.start() }
        }
        .defaultSize(width: 1080, height: 720)
        .windowToolbarStyle(.unified)

        MenuBarExtra {
            MenuBarPopover().environment(model)
        } label: {
            Image(systemName: model.syncing ? "arrow.triangle.2.circlepath" : "waveform")
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView()
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    weak var model: AppModel?

    /// Quitting mid-add would leave half-copied files on the iPod, so ask first.
    @MainActor
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let model, !model.installs.isEmpty else { return .terminateNow }
        let n = model.installs.count
        let alert = NSAlert()
        alert.messageText = n == 1 ? "A book is still being added to your iPod" : "\(n) books are still being added to your iPod"
        alert.informativeText = "If you quit now, the add is cancelled. iVox cleans up the partly copied files the next time you add a book."
        alert.addButton(withTitle: "Keep Adding")
        alert.addButton(withTitle: "Quit Anyway")
        guard alert.runModal() == .alertSecondButtonReturn else { return .terminateCancel }
        for id in Array(model.installs.keys) { model.cancelInstall(id) }
        return .terminateNow
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Again here: SwiftUI settles the activation policy during launch, after App.init.
        AppSettings.applyDockPolicy(AppSettings.showInDock())
    }
}
