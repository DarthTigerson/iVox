import AppKit
import SwiftUI

@main
struct IVoxApp: App {
    @ViewState private var model = AppModel()

    init() {
        // Running the bare binary (not the .app) still gets a Dock icon and a key window.
        NSApplication.shared.setActivationPolicy(.regular)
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
    }
}
