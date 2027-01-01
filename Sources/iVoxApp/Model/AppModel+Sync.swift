import Foundation
import IVoxCore

/// Device detection (initial scan + mount notifications) and syncing.
extension AppModel {
    var syncBlockedReason: String? {
        if syncing { return "A sync is running" }
        if device == nil { return noDeviceText }
        if driver == nil { return "iPod not available" }
        if !isLoggedIn { return "Sign in to Audiobookshelf first" }
        return nil
    }
    var canSync: Bool { syncBlockedReason == nil }

    /// "No iPod connected", or "Incompatible iPod connected" when an iPod iVox can't drive yet is plugged in.
    var noDeviceText: String { incompatibleIPod == nil ? "No iPod connected" : "Incompatible iPod connected" }

    // MARK: Detection

    /// Starts watching for iPods. Does nothing with IVOX_DISABLE_DEVICE or in demo mode.
    func startDeviceMonitoring() {
        guard !deviceDisabled, !demoMode, monitor == nil else { return }
        monitor = DeviceMonitor(onMount: { [weak self] in self?.volumeMounted($0) },
                                onUnmount: { [weak self] in self?.volumeUnmounted($0) })
        let volumes = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: nil, options: [.skipHiddenVolumes]) ?? []
        if let url = ShuffleDriver.detect(in: volumes).first { attach(url) }
        if let url = IPodVolume.detect(in: volumes).first(where: { ShuffleDriver.detect(in: [$0]).isEmpty }) {
            incompatibleIPod = url
            incompatibleModel = IPodVolume.model(of: url)
        }
    }

    func volumeMounted(_ url: URL) {
        guard !deviceDisabled else { return }
        if ShuffleDriver.detect(in: [url]).isEmpty {
            if !IPodVolume.detect(in: [url]).isEmpty {
                incompatibleIPod = url
                incompatibleModel = IPodVolume.model(of: url)
            }
            return
        }
        guard driver == nil else { return }
        attach(url)
    }

    func volumeUnmounted(_ url: URL) {
        if incompatibleIPod?.standardizedFileURL.path == url.standardizedFileURL.path { incompatibleIPod = nil }
        guard let d = driver, d.mountURL.standardizedFileURL.path == url.standardizedFileURL.path else { return }
        driver = nil
        device = nil
        deviceIdentity = nil
        autoSyncedMount = nil
    }

    private func attach(_ url: URL) {
        guard let d = try? ShuffleDriver(mountURL: url, speech: SaySpeechSynthesizer(), backupDirectory: backupDirectory) else { return }
        driver = d
        // Read-only lookup in macOS's com.apple.iPod defaults; nil → drawn as silver.
        deviceIdentity = DeviceIdentityLookup.current(familyId: nil)
        Task {
            await refreshDevice()
            await autoSync(url)
        }
    }

    /// One automatic sync per plug-in; repeated mount notifications for the same volume are ignored.
    func autoSync(_ url: URL) async {
        guard autoSyncedMount != url, isLoggedIn else { return }
        autoSyncedMount = url
        await syncNow()
    }

    /// After sign-in: sync an iPod that was plugged in while signed out.
    func syncPluggedInDevice() async {
        if let d = driver { await autoSync(d.mountURL) }
    }

    // MARK: Sync

    /// Reads listening from the iPod, reports it to ABS, writes newer server positions back, logs the result.
    func syncNow() async {
        guard canSync, let driver, let session else { return }
        syncing = true            // set before the first await: a second call bails out on canSync
        defer { syncing = false }

        // Check the server first so an outage gives one clear message instead of one error per book.
        do {
            _ = try await session.withClient { try await $0.libraries() }
        } catch {
            handleServerError(error)
            record(error: "Sync skipped: \(Self.describe(error, signingIn: false))")
            return
        }

        let engine = makeEngine(for: driver)
        let backups = backupDirectory
        do {
            let report = try await onDevice { try await engine.run(driver: driver, backupDirectory: backups) }
            let books = StateStore.default(for: driver.kind).load().books
            let titles = Dictionary(books.map { ($0.libraryItemId, $0.title) }, uniquingKeysWith: { a, _ in a })
            let entry = SyncLogEntry(report: report, titles: titles)
            try? syncLog.append(entry)
            log = syncLog.load()
            lastReport = report
            notifySyncFinished(entry)
            if auth != .signedIn { auth = .signedIn }
            await refreshProgress()
        } catch {
            record(error: "Sync failed: \(Self.describe(error, signingIn: false))")
        }
        await refreshDevice()
    }

    /// A failed sync still shows up in the Sync log.
    private func record(error message: String) {
        let entry = SyncLogEntry(date: Date(), listened: 0, books: [], errors: [message])
        try? syncLog.append(entry)
        log = syncLog.load()
        errorMessage = message
        notifySyncFinished(entry)
    }

    /// Notification with the result ("+42 min synced to Audiobookshelf"). Never in demo or snapshot mode.
    private func notifySyncFinished(_ entry: SyncLogEntry) {
        guard !demoMode, snapshotDirectory == nil else { return }
        SyncNotifier.post(entry)
    }
}
