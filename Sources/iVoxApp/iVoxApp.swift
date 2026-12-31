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
                .task { await model.start() }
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
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Again here: SwiftUI settles the activation policy during launch, after App.init.
        AppSettings.applyDockPolicy(AppSettings.showInDock())
    }
}
