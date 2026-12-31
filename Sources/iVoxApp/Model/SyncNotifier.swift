import AppKit
import Foundation
import IVoxCore
import UserNotifications

/// Posts "+42 min synced to Audiobookshelf" when a sync finishes.
@MainActor
enum SyncNotifier {
    /// UNUserNotificationCenter raises an exception in a process without a bundle id (the bare `swift build`
    /// binary), so notifications only happen when running as iVox.app.
    static var isAvailable: Bool {
        Bundle.main.bundleIdentifier != nil && Bundle.main.bundleURL.pathExtension == "app"
    }

    private static let presenter = ForegroundPresenter()

    /// Asks for permission the first time (the system only prompts once), then posts.
    static func post(_ entry: SyncLogEntry) {
        guard isAvailable else { return }
        let body = entry.notificationBody
        Task {
            let center = UNUserNotificationCenter.current()
            center.delegate = presenter
            guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return }
            let content = UNMutableNotificationContent()
            content.title = "iVox"
            content.body = body
            content.threadIdentifier = "sync"
            try? await center.add(UNNotificationRequest(identifier: "sync-\(entry.id.uuidString)", content: content, trigger: nil))
        }
    }

    /// By default nothing shows while the app is active (common when syncing from the menu bar). Show a banner
    /// unless the main window is key, where the result is already on screen.
    final class ForegroundPresenter: NSObject, UNUserNotificationCenterDelegate {
        nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                                willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
            let mainWindowKey = await MainActor.run {
                NSApp.keyWindow?.identifier?.rawValue.hasPrefix("main") == true
            }
            return mainWindowKey ? [.list] : [.banner, .list]
        }
    }
}

extension SyncLogEntry {
    /// "+42 min synced to Audiobookshelf · Chapter 7 finished", "Synced — no new listening",
    /// or the error for a sync that didn't happen.
    var notificationBody: String {
        // A failed/skipped sync is logged with no books and its message as the only error.
        if books.isEmpty, listened < 30, let error = errors.first { return error }
        var parts = [listened >= 30 ? "+\(Format.listened(listened)) synced to Audiobookshelf" : "Synced — no new listening"]
        parts += headline.components(separatedBy: " · ").dropFirst()   // "Finished …" / "Chapter 7 finished"
        if !errors.isEmpty { parts.append("\(errors.count) problem\(errors.count == 1 ? "" : "s")") }
        return parts.joined(separator: " · ")
    }
}
