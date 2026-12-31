import Foundation
import IVoxCore

/// `IVOX_DEMO=1` sample data for screenshots. Nothing here touches the network, the Keychain,
/// UserDefaults or a device (the demo iPod has no driver, so add/remove/sync are no-ops).
extension AppModel {
    func loadDemo() {
        let samples: [(String, String, Double, Int64)] = [
            ("The Sun Archive", "Mira Calder", 10.3, 412), ("The Salt House", "Beatrice Fen", 7.2, 288),
            ("Slow Voltage", "Theo Larkin", 11.4, 456), ("Green Hours", "Leona Ash", 8.9, 356),
            ("North of Sound", "Jonas Rook", 9.65, 386), ("A Quiet Orbit", "Eden Matsuda", 8.0, 320),
            ("Wild Signals", "Nora Vale", 6.05, 242), ("Paper Lanterns", "Ito Haruka", 12.5, 1900),
            ("The Long Field", "Sam Okafor", 5.5, 220), ("Glass Weather", "Ines Moreau", 9.1, 364),
        ]
        books = samples.enumerated().map { i, s in
            let dur = s.2 * 3600
            let n = 16 + i
            let chapters = (0..<n).map { c in ABSChapter(id: c, start: dur / Double(n) * Double(c), end: dur / Double(n) * Double(c + 1), title: "Chapter \(c + 1)") }
            return ABSBook(id: "demo-\(i)", title: s.0, author: s.1, duration: dur, chapters: chapters, audioFiles: [], sizeBytes: s.3 * 1_000_000)
        }
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        for (i, f) in [(0, 0.34), (1, 0.54), (3, 0.75), (4, 0.62), (5, 0.18), (8, 1.0)] {
            let b = books[i]
            progress[b.id] = ABSProgress(libraryItemId: b.id, currentTime: b.duration * f, duration: b.duration,
                                         progress: f, isFinished: f >= 1, lastUpdate: now - Int64(i) * 3_600_000)
        }
        heroDetail = books[0]
        serverConfig = ServerConfig(baseURL: URL(string: "https://abs.example.com")!, username: "reader")
        libraries = [ABSLibrary(id: "lib", name: "Audiobooks", mediaType: "book")]
        selectedLibraryId = "lib"
        auth = .signedIn

        let onDevice = [0, 4, 5].map { i -> BookOnDevice in
            let b = books[i]
            return BookOnDevice(libraryItemId: b.id, title: b.title, author: b.author, duration: b.duration,
                                chapters: b.chapters.map { DeviceChapter(index: $0.id, path: "/iPod_Control/Music/F00/IVOX\($0.id).m4a", bookStart: $0.start, duration: $0.end - $0.start) })
        }
        device = DeviceStatus(mountURL: URL(fileURLWithPath: "/Volumes/IPOD"), name: "iPod shuffle", kind: .shuffle4G,
                              totalBytes: 2_000_000_000, freeBytes: 882_000_000, books: onDevice,
                              positions: Dictionary(uniqueKeysWithValues: onDevice.map { ($0.libraryItemId, progress[$0.libraryItemId]?.currentTime ?? 0) }))
        installs[books[6].id] = .preparing(0.64)

        let cal = Calendar.current
        let minutes: [Double] = [38, 72, 41, 95, 63, 30, 42]
        log = minutes.enumerated().reversed().map { i, m in
            let date = cal.date(byAdding: .day, value: -(6 - i), to: cal.date(bySettingHour: 9, minute: 41, second: 0, of: Date())!)!
            let b = books[[0, 4, 5][i % 3]]
            return SyncLogEntry(date: date, listened: m * 60,
                                books: [.init(libraryItemId: b.id, title: b.title, listened: m * 60, position: b.duration * 0.3,
                                              finishedChapters: i == 6 ? [6] : [], isFinished: false)],
                                errors: i == 2 ? ["Glass Weather: The server answered with error 503."] : [])
        }
    }
}
