import AppKit

/// Volume mount/unmount notifications from NSWorkspace, delivered on the main actor.
@MainActor
final class DeviceMonitor {
    private var tokens: [NSObjectProtocol] = []

    init(onMount: @escaping @MainActor (URL) -> Void, onUnmount: @escaping @MainActor (URL) -> Void) {
        let nc = NSWorkspace.shared.notificationCenter
        func observe(_ name: Notification.Name, _ handler: @escaping @MainActor (URL) -> Void) -> NSObjectProtocol {
            nc.addObserver(forName: name, object: nil, queue: .main) { note in
                guard let url = note.userInfo?[NSWorkspace.volumeURLUserInfoKey] as? URL else { return }
                MainActor.assumeIsolated { handler(url) }
            }
        }
        tokens = [observe(NSWorkspace.didMountNotification, onMount),
                  observe(NSWorkspace.didUnmountNotification, onUnmount)]
    }

    func stop() {
        tokens.forEach { NSWorkspace.shared.notificationCenter.removeObserver($0) }
        tokens = []
    }
}
