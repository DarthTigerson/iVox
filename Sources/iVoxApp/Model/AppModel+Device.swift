import AppKit
import Foundation
import IVoxCore

/// Stand-in when signed out: removing a book doesn't talk to ABS, but SyncEngine wants a service.
struct OfflineProgressService: ProgressService {
    func progress(itemId: String) async throws -> ABSProgress? { throw ABSError.unauthorized }
    func updateProgress(_ p: ABSProgress) async throws { throw ABSError.unauthorized }
    func syncLocalSession(_ s: ListeningSession, deviceName: String) async throws { throw ABSError.unauthorized }
}

enum AppError: LocalizedError {
    case deviceGone, noAudio, busy
    var errorDescription: String? {
        switch self {
        case .deviceGone: "The iPod was disconnected."
        case .noAudio: "This book has no audio files on the server."
        case .busy: "The iPod is busy."
        }
    }
}

extension AppModel {
    static let deviceName = "iPod shuffle"

    func makeEngine(for driver: ShuffleDriver) -> SyncEngine {
        SyncEngine(store: StateStore.default(for: driver.kind),
                   service: session.map { $0 as ProgressService } ?? OfflineProgressService(),
                   deviceName: Self.deviceName)
    }

    /// Runs `op` after every earlier device operation has finished, so the iPod is only ever written by one thing.
    func onDevice<T: Sendable>(_ op: @escaping @Sendable () async throws -> T) async throws -> T {
        let previous = deviceQueueTail
        let task = Task<T, Error> {
            await previous?.value
            return try await op()
        }
        deviceQueueTail = Task { _ = try? await task.value }
        return try await task.value
    }

    /// Re-reads capacity and iVox's record of the books on the iPod.
    func refreshDevice() async {
        guard let driver else { if !demoMode { device = nil }; return }
        let store = StateStore.default(for: driver.kind)
        let read = await Task.detached { () -> (Int64, Int64, IVoxState, [String: Double])? in
            guard let cap = try? driver.capacity() else { return nil }
            let state = store.load()
            return (cap.total, cap.free, state, Self.livePositions(state: state, driver: driver))
        }.value
        guard self.driver === driver else { return }   // unplugged meanwhile
        guard let (total, free, state, positions) = read else {
            errorMessage = "The iPod couldn't be read. Was it unplugged?"
            return
        }
        device = DeviceStatus(mountURL: driver.mountURL, name: Self.deviceName, kind: driver.kind,
                              totalBytes: total, freeBytes: free, books: state.books, positions: positions)
    }

    /// Where the iPod's bookmarks put each book now: the last pushed position, moved on by any listening
    /// since (read-only; the same reading of iTunesStats a sync does). Falls back to the pushed positions
    /// when the stats can't be read.
    nonisolated static func livePositions(state: IVoxState, driver: ShuffleDriver) -> [String: Double] {
        var positions = state.snapshot?.pushedPosition ?? [:]
        guard let stats = try? driver.readStats() else { return positions }
        let byPath = Dictionary(stats.map { ($0.path, $0) }, uniquingKeysWith: { $1 })
        for book in state.books {
            let r = SyncPlanner.plan(book: book, stats: byPath, previous: state.snapshot, server: nil, now: Date(),
                                     newSessionId: { "" })
            positions[book.libraryItemId] = r.devicePosition
        }
        return positions
    }

    /// Removes a book (files + database entries) from the iPod.
    func remove(bookId: String) async {
        guard let driver, !removing.contains(bookId) else { return }
        removing.insert(bookId)
        defer { removing.remove(bookId) }
        let engine = makeEngine(for: driver)
        do {
            try await onDevice { try engine.removeBook(libraryItemId: bookId, driver: driver) }
        } catch {
            errorMessage = "Couldn't remove the book: \(Self.describe(error, signingIn: false))"
        }
        await refreshDevice()
    }
}

extension AppModel {
    /// Owner override ("2015-gold"), parsed; nil when not set.
    private var override: (ShuffleRevision, IPodColour)? {
        guard let id = deviceIdentity, let raw = colourOverrides[id.serial] else { return nil }
        let parts = raw.split(separator: "-", maxSplits: 1).map(String.init)
        guard parts.count == 2, let r = ShuffleRevision(rawValue: parts[0]), let c = IPodColour(rawValue: parts[1]) else { return nil }
        return (r, c)
    }

    /// Case colour of the connected iPod: the owner's choice if set, else the serial lookup.
    var deviceColour: IPodColour? {
        guard let id = deviceIdentity else { return nil }
        return override?.1 ?? id.colour
    }

    /// Revision of the connected iPod (picks the right shade of its colour).
    var deviceRevision: ShuffleRevision? { override?.0 ?? deviceIdentity?.revision }

    /// Apple's name for the connected model with its colour: "Orange iPod shuffle (4th generation, 2010)".
    var deviceModelLabel: String? {
        guard deviceIdentity != nil else { return nil }
        let colour = deviceColour?.displayName ?? "Silver"
        let gen = deviceRevision.map { "4th generation, \($0.title)" } ?? "4th generation"
        return "\(colour) iPod shuffle (\(gen))"
    }

    /// nil = back to automatic (serial lookup).
    func setDeviceColour(_ choice: (ShuffleRevision, IPodColour)?) {
        guard let id = deviceIdentity else { return }
        colourOverrides[id.serial] = choice.map { "\($0.0.rawValue)-\($0.1.rawValue)" }
        UserDefaults.standard.set(colourOverrides, forKey: "deviceColourOverrides")
    }
}

extension AppModel {
    /// Why Eject is unavailable right now (nil = can eject).
    var ejectBlockedReason: String? {
        if device == nil { return "No iPod connected" }
        if syncing { return "Wait for the sync to finish" }
        if !installs.isEmpty { return "Wait until the book has been added" }
        return nil
    }

    /// Unmounts and ejects the iPod so it's safe to unplug. Detection sees the unmount and clears `device`.
    func ejectDevice() async {
        guard ejectBlockedReason == nil, let url = device?.mountURL else { return }
        ejecting = true
        defer { ejecting = false }
        do {
            try await Task.detached { try NSWorkspace.shared.unmountAndEjectDevice(at: url) }.value
        } catch {
            errorMessage = "Couldn’t eject the iPod: \(error.localizedDescription). Close anything using it (like Finder windows) and try again."
        }
    }
}
