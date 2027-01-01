import Foundation
import SwiftUI
import IVoxCore
import Observation

/// App state. Views are thin and call into this; all engine work goes through IVoxCore.
@MainActor @Observable
final class AppModel {
    // MARK: Launch switches

    /// `IVOX_DISABLE_DEVICE=1` (environment) or `-IVOX_DISABLE_DEVICE` / `IVOX_DISABLE_DEVICE=1` (argument):
    /// never look for, read or write an iPod. Used for smoke tests with a real iPod plugged in.
    let deviceDisabled: Bool
    /// `IVOX_DEMO=1`: sample books, log and a fake (driverless) iPod for screenshots. Never writes anything.
    let demoMode: Bool
    /// `IVOX_SNAPSHOT=<dir>`: render every screen to PNG and quit (see Snapshotter).
    let snapshotDirectory: URL?

    // MARK: State

    var selection: Screen? = .library
    var serverConfig: ServerConfig?
    var auth: AuthState = .signedOut
    var libraries: [ABSLibrary] = []
    var selectedLibraryId: String?
    var books: [ABSBook] = []
    var progress: [String: ABSProgress] = [:]
    /// Listening stats from Audiobookshelf (all devices). Nil until loaded / when offline → iPod sync log is used.
    var serverStats: ABSListeningStats?
    var loadingBooks = false
    var device: DeviceStatus?
    /// Serial, colour and model of the connected shuffle as macOS recorded it (nil when unknown / none).
    var deviceIdentity: DeviceIdentity?
    /// An iPod iVox can't drive yet (e.g. an iPod nano) is plugged in at this mount point.
    var incompatibleIPod: URL?
    /// What that iPod is (e.g. `.nano`), from its database files.
    var incompatibleModel: IPodModel = .unknown
    /// True while an Eject is in progress.
    var ejecting = false
    /// Owner-chosen case colour per serial, when the serial table guesses wrong. Stored in UserDefaults.
    var colourOverrides: [String: String] = UserDefaults.standard.dictionary(forKey: "deviceColourOverrides") as? [String: String] ?? [:]
    var syncing = false
    var lastReport: SyncReport?
    var log: [SyncLogEntry] = []
    var installs: [String: InstallPhase] = [:]
    var errorMessage: String?
    /// Books being removed from the iPod right now.
    var removing: Set<String> = []
    /// A book waiting for "Remove from the iPod?" confirmation (right-click Remove; the dialog lives in RootView).
    var pendingRemoval: String?
    /// Expanded copies (with chapters) of the "Continue listening" books, by id, fetched as their hero page shows.
    var heroDetails: [String: ABSBook] = [:]
    /// "Up next" suggestions the user waved away (by suggested book id), until the app quits.
    var dismissedUpNext: Set<String> = []
    /// Series / collection / author / narrator page open in the Library (nil = the shelf).
    var libraryDetail: LibraryDetail?
    /// ABS collections of the selected library (empty when the server has none or they failed to load).
    var collections: [ABSCollection] = []
    /// ABS authors of the selected library (bio + photo), matched to author groups by name. Empty when they failed to load.
    var authors: [ABSAuthor] = []

    var isLoggedIn: Bool { auth.isSignedIn }

    // MARK: Engine

    @ObservationIgnored var session: ABSSession? {
        didSet { coverCache.session = session; authorPhotos.session = session }
    }
    @ObservationIgnored let coverCache = CoverCache()
    @ObservationIgnored let authorPhotos = CoverCache.authorPhotos()
    /// Driver for the connected iPod (nil when none, when detection is disabled, and in demo mode).
    @ObservationIgnored var driver: ShuffleDriver?
    /// Tail of the serial queue every device write goes through (adds, removes, syncs).
    @ObservationIgnored var deviceQueueTail: Task<Void, Never>?
    @ObservationIgnored var installTasks: [String: Task<Void, Never>] = [:]
    @ObservationIgnored var monitor: DeviceMonitor?
    /// Volume already auto-synced since it was mounted.
    @ObservationIgnored var autoSyncedMount: URL?
    @ObservationIgnored let defaults: UserDefaults
    @ObservationIgnored let syncLog: SyncLog
    @ObservationIgnored let backupDirectory: URL
    @ObservationIgnored let downloadsDirectory: URL

    init(environment: [String: String] = ProcessInfo.processInfo.environment,
         arguments: [String] = ProcessInfo.processInfo.arguments,
         defaults: UserDefaults = .standard) {
        func flag(_ name: String) -> Bool {
            environment[name] == "1" || arguments.contains("-\(name)") || arguments.contains("\(name)=1")
        }
        deviceDisabled = flag("IVOX_DISABLE_DEVICE")
        demoMode = flag("IVOX_DEMO")
        snapshotDirectory = environment["IVOX_SNAPSHOT"].flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0) }
        self.defaults = defaults
        syncLog = .default
        backupDirectory = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Documents/iVox-ipod-backups")
        downloadsDirectory = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("iVox/downloads", isDirectory: true)
        serverConfig = Self.loadServerConfig(defaults)
        selectedLibraryId = defaults.string(forKey: Keys.libraryId)
    }

    /// Called once when the main window appears.
    func start() async {
        if let dir = snapshotDirectory {
            Task {
                await Snapshotter.run(model: self, to: dir,
                                      windows: [("menubar", AnyView(MenuBarPopover().environment(self))),
                                                ("settings", AnyView(SettingsView()))])
            }
        }
        if demoMode { loadDemo(); return }
        log = syncLog.load()
        selection = serverConfig == nil ? .server : .library
        startDeviceMonitoring()
        await restoreSession()
        if !isLoggedIn { selection = .server }
        await syncPluggedInDevice()
    }

    // MARK: Server config (UserDefaults; tokens live in the Keychain via ABSSession)

    enum Keys {
        static let serverURL = "serverURL"
        static let username = "username"
        static let libraryId = "libraryId"
    }

    static func loadServerConfig(_ d: UserDefaults) -> ServerConfig? {
        guard let s = d.string(forKey: Keys.serverURL), let url = URL(string: s) else { return nil }
        return ServerConfig(baseURL: url, username: d.string(forKey: Keys.username) ?? "")
    }

    func saveServerConfig(_ c: ServerConfig?) {
        serverConfig = c
        defaults.set(c?.baseURL.absoluteString, forKey: Keys.serverURL)
        defaults.set(c?.username, forKey: Keys.username)
    }

}
