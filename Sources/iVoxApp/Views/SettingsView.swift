import ServiceManagement
import SwiftUI

/// Settings window (⌘,): audio for the iPod, finished books, login item and Dock icon.
struct SettingsView: View {
    @AppStorage(AppSettings.Keys.audioQuality) private var audioQuality = AppSettings.AudioQuality.original.rawValue
    @AppStorage(AppSettings.Keys.autoTidy) private var autoTidy = AppSettings.AutoTidy.ask.rawValue
    @AppStorage(AppSettings.Keys.showInDock) private var showInDock = true

    @ViewState private var loginStatus: SMAppService.Status = SMAppService.mainApp.status
    @ViewState private var loginError: String?

    var body: some View {
        Form {
            Section {
                Picker("Audio for iPod", selection: $audioQuality) {
                    ForEach(AppSettings.AudioQuality.allCases) { Text($0.title).tag($0.rawValue) }
                }
                .pickerStyle(.segmented)
                Text(audioQuality == AppSettings.AudioQuality.compact.rawValue
                     ? "Re-encodes speech at a lower bitrate so more books fit. Applies to books you add from now on."
                     : "Keeps the audio as it is on Audiobookshelf. Applies to books you add from now on.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section {
                Picker("Finished books on iPod", selection: $autoTidy) {
                    ForEach(AppSettings.AutoTidy.allCases) { Text($0.title).tag($0.rawValue) }
                }
                Text("After a sync, iVox can list books you’ve finished so you can remove them with one click. Nothing is removed without asking.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section {
                Toggle("Open at login", isOn: Binding(get: { loginStatus == .enabled || loginStatus == .requiresApproval },
                                                      set: setOpenAtLogin))
                if let note = loginNote {
                    Text(note).font(.caption).foregroundStyle(loginError == nil ? Color.secondary : Color.orange)
                }
                Toggle("Show in Dock", isOn: $showInDock)
                Text(showInDock ? "iVox is always in the menu bar too."
                                : "iVox lives in the menu bar only. Open the window from the menu bar icon.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
        .onChange(of: showInDock) { _, show in AppSettings.applyDockPolicy(show) }
        .onAppear { loginStatus = SMAppService.mainApp.status }
    }

    private var loginNote: String? {
        if let loginError { return loginError }
        if loginStatus == .requiresApproval { return "Allow iVox in System Settings › General › Login Items." }
        return nil
    }

    private func setOpenAtLogin(_ on: Bool) {
        loginError = nil
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            loginError = Bundle.main.bundleURL.pathExtension == "app"
                ? "Couldn’t change the login item: \(error.localizedDescription)"
                : "Open at login only works when iVox runs as an app (build/iVox.app)."
        }
        loginStatus = SMAppService.mainApp.status
    }
}
