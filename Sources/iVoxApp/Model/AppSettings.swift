import AppKit
import Foundation

/// Preferences shown in the Settings window (stored in UserDefaults via `@AppStorage`).
enum AppSettings {
    enum Keys {
        /// "original" | "compact" — how audio is encoded for the iPod.
        static let audioQuality = "audioQuality"
        /// "ask" | "never" — offer to remove finished books from the iPod after a sync.
        static let autoTidy = "autoTidy"
        /// Bool, default true. Off = menu bar only (no Dock icon, no app menu).
        static let showInDock = "showInDock"
    }

    enum AudioQuality: String, CaseIterable, Identifiable {
        case original, compact
        var id: String { rawValue }
        var title: String { self == .original ? "Original" : "Compact" }
    }

    enum AutoTidy: String, CaseIterable, Identifiable {
        case ask, never
        var id: String { rawValue }
        var title: String { self == .ask ? "Ask to remove" : "Never" }
    }

    static func showInDock(_ d: UserDefaults = .standard) -> Bool {
        d.object(forKey: Keys.showInDock) == nil ? true : d.bool(forKey: Keys.showInDock)
    }

    /// Dock icon on (.regular) or menu-bar only (.accessory). The menu bar extra is there either way.
    @MainActor static func applyDockPolicy(_ show: Bool) {
        NSApplication.shared.setActivationPolicy(show ? .regular : .accessory)
        // Dropping to .accessory deactivates the app; keep the window the user is looking at in front.
        if !show { NSApplication.shared.activate() }
    }
}

extension AppModel {
    /// Audio quality chosen in Settings (raw value of `AppSettings.AudioQuality`).
    var audioQualitySetting: AppSettings.AudioQuality {
        defaults.string(forKey: AppSettings.Keys.audioQuality).flatMap(AppSettings.AudioQuality.init) ?? .original
    }

    /// Finished-books behaviour chosen in Settings.
    var autoTidySetting: AppSettings.AutoTidy {
        defaults.string(forKey: AppSettings.Keys.autoTidy).flatMap(AppSettings.AutoTidy.init) ?? .ask
    }
}
