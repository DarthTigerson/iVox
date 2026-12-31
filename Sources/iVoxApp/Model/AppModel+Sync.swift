import Foundation
import IVoxCore

extension AppModel {
    var syncBlockedReason: String? {
        if syncing { return "A sync is running" }
        if device == nil { return "No iPod connected" }
        if driver == nil { return "iPod not available" }
        if !isLoggedIn { return "Sign in to Audiobookshelf first" }
        return nil
    }
    var canSync: Bool { syncBlockedReason == nil }

    func syncNow() async {}
}
