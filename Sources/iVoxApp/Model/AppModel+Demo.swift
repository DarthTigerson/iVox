import AppKit
import IVoxCore
import SwiftUI

/// `IVOX_DEMO=1` sample data for screenshots. Nothing here touches the network, the Keychain,
/// UserDefaults or a device (the demo iPod has no driver, so add/remove/sync are no-ops).
extension AppModel {
    func loadDemo() {
        // (title, author, hours, MB, series, sequence)
        let samples: [(String, String, Double, Int64, String?, String?)] = [
            ("The Sun Archive", "Mira Calder", 10.3, 412, nil, nil), ("The Salt House", "Beatrice Fen", 7.2, 288, nil, nil),
            ("Slow Voltage", "Theo Larkin", 11.4, 456, nil, nil), ("Green Hours", "Leona Ash", 8.9, 356, nil, nil),
            ("North of Sound", "Jonas Rook", 9.65, 386, "The Sound Trilogy", "1"),
            ("A Quiet Orbit", "Eden Matsuda", 8.0, 320, "Orbit Cycle", "2"),
            ("Wild Signals", "Nora Vale", 6.05, 242, nil, nil), ("Paper Lanterns", "Ito Haruka", 12.5, 1900, nil, nil),
            ("The Long Field", "Sam Okafor", 5.5, 220, "Long Field Saga", "1"), ("Glass Weather", "Ines Moreau", 9.1, 364, nil, nil),
            ("Harvest Light", "Sam Okafor", 6.2, 200, "Long Field Saga", "2"),
            ("Winter Acre", "Sam Okafor", 7.0, 240, "Long Field Saga", "3"),
            ("Far Orbit", "Eden Matsuda", 8.4, 330, "Orbit Cycle", "3"),
            ("The Last Orbit", "Eden Matsuda", 9.0, 350, "Orbit Cycle", "4"),
            ("First Light", "Eden Matsuda", 7.5, 300, "Orbit Cycle", "1"),
            ("Under the Sound", "Jonas Rook", 9.0, 360, "The Sound Trilogy", "2"),
            ("Beyond the Sound", "Jonas Rook", 10.1, 404, "The Sound Trilogy", "3"),
        ]
        let narrators = ["Alex Moreno", "Priya Shah", "Tom Whitfield", "June Calloway", "Kenji Aoki"]
        books = samples.enumerated().map { i, s in
            let dur = s.2 * 3600
            let n = 16 + i
            let chapters = (0..<n).map { c in ABSChapter(id: c, start: dur / Double(n) * Double(c), end: dur / Double(n) * Double(c + 1), title: "Chapter \(c + 1)") }
            return ABSBook(id: "demo-\(i)", title: s.0, author: s.1, duration: dur, chapters: chapters, audioFiles: [], sizeBytes: s.3 * 1_000_000,
                           series: s.4.map { [ABSSeriesRef(name: $0, sequence: s.5)] } ?? [],
                           narrators: [narrators[i % narrators.count]] + (i % 5 == 0 ? ["Rosa Delgado"] : []),
                           addedAt: Date().addingTimeInterval(-Double((i * 7 + 3) % 17) * 86_400 * 4),
                           publishedYear: 1998 + (i * 5) % 27)
        }
        collections = [
            ABSCollection(id: "col-evenings", name: "Cosy evenings", bookIds: [1, 3, 7, 9, 6].map { "demo-\($0)" }),
            ABSCollection(id: "col-scifi", name: "Space & signals", bookIds: [5, 12, 13, 14, 2, 6].map { "demo-\($0)" }),
            ABSCollection(id: "col-road", name: "Road trip", bookIds: ["demo-4", "demo-15"]),
        ]
        let bios: [(String, String)] = [
            ("Eden Matsuda", "Eden Matsuda writes quiet, character-driven science fiction about the people who keep long voyages running: cooks, mechanics, the night-shift navigator nobody thanks. Before writing full time she spent a decade as a flight controller, and the Orbit Cycle grew out of the notebooks she kept on long overnight passes. She lives by the sea in Hokkaido with two cats and an unreasonable number of radios, and is at work on a fifth Orbit book."),
            ("Sam Okafor", "Sam Okafor grew up on a farm outside Enugu and now teaches writing in Leeds. The Long Field Saga follows three generations of one family and the land they can't quite leave."),
            ("Jonas Rook", "Norwegian-born thriller writer. The Sound Trilogy is set along the fjords he sailed as a boy."),
            ("Mira Calder", "Mira Calder is an archivist turned novelist. The Sun Archive is her debut."),
            ("Beatrice Fen", "Beatrice Fen writes coastal gothic from a draughty cottage on the Norfolk coast."),
            ("Theo Larkin", "A former network engineer, Theo Larkin writes fast near-future thrillers about the systems we forget we depend on."),
            ("Leona Ash", "Leona Ash is a botanist and novelist whose books grow slowly and then all at once."),
            ("Nora Vale", "Nora Vale spent ten years as a wildlife sound recordist before turning to fiction."),
            ("Ito Haruka", "Ito Haruka writes historical fiction set in Edo-period Japan."),
            ("Ines Moreau", "Ines Moreau writes speculative fiction about weather, memory and the things we can't keep."),
        ]
        authors = bios.map { name, bio in
            ABSAuthor(id: "au-" + Self.slug(name), name: name, description: bio, imagePath: "demo",
                      numBooks: books.filter { $0.author == name }.count)
        }
        for a in authors {
            if let photo = Self.demoArt("author-" + Self.slug(a.name)) ?? (a.name == "Eden Matsuda" ? Self.demoPortrait() : nil) {
                authorPhotos.store(photo, for: a.id)
            }
        }
        for b in books {
            if let cover = Self.demoArt(Self.slug(b.title)) { coverCache.store(cover, for: b.id) }
        }
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        for (i, f) in [(0, 0.34), (1, 0.54), (3, 0.75), (4, 0.62), (5, 0.18), (8, 1.0), (9, 1.0), (14, 1.0)] {
            let b = books[i]
            progress[b.id] = ABSProgress(libraryItemId: b.id, currentTime: b.duration * f, duration: b.duration,
                                         progress: f, isFinished: f >= 1, lastUpdate: now - Int64(i) * 3_600_000)
        }
        for b in books { heroDetails[b.id] = b }
        if Self.demoArt(Self.slug(books[0].title)) == nil,
           let cover = Self.demoCover(title: books[0].title, author: books[0].author) { coverCache.store(cover, for: books[0].id) }
        serverConfig = ServerConfig(baseURL: URL(string: "https://abs.example.com")!, username: "reader")
        libraries = [ABSLibrary(id: "lib", name: "Audiobooks", mediaType: "book")]
        selectedLibraryId = "lib"
        auth = .signedIn

        let onDevice = [0, 4, 5, 8].map { i -> BookOnDevice in
            let b = books[i]
            return BookOnDevice(libraryItemId: b.id, title: b.title, author: b.author, duration: b.duration,
                                chapters: b.chapters.map { DeviceChapter(index: $0.id, path: "/iPod_Control/Music/F00/IVOX\($0.id).m4a", bookStart: $0.start, duration: $0.end - $0.start) })
        }
        device = DeviceStatus(mountURL: URL(fileURLWithPath: "/Volumes/IPOD"), name: "iPod shuffle", kind: .shuffle4G,
                              totalBytes: 2_000_000_000, freeBytes: 882_000_000, books: onDevice,
                              positions: Dictionary(uniqueKeysWithValues: onDevice.map { ($0.libraryItemId, progress[$0.libraryItemId]?.currentTime ?? 0) }))
        deviceIdentity = DeviceIdentity(serial: "CC4KDFDM", colour: .orange, modelName: "iPod shuffle (4th generation)",
                                        familyId: DeviceIdentityLookup.shuffle4GFamilyId)
        installs[books[6].id] = .preparing(0.64)
        // `IVOX_DEMO_NO_IPOD=1`: the same sample library with nothing plugged in.
        if ProcessInfo.processInfo.environment["IVOX_DEMO_NO_IPOD"] == "1" {
            device = nil
            deviceIdentity = nil
            installs = [:]
        }
        // `IVOX_DEMO_INCOMPATIBLE=1`: nothing iVox can drive, but an unsupported iPod is plugged in.
        if ProcessInfo.processInfo.environment["IVOX_DEMO_INCOMPATIBLE"] == "1" {
            device = nil
            deviceIdentity = nil
            installs = [:]
            incompatibleIPod = URL(fileURLWithPath: "/Volumes/iPod")
            incompatibleModel = .nano
        }

        let cal = Calendar.current
        let minutes: [Double] = [38, 72, 41, 95, 63, 30, 42]
        // Server-style stats (all devices) for the Stats page: 30 days, a few gaps, this week = the log above.
        var days: [String: Double] = [:]
        for back in 0..<30 {
            let d = cal.date(byAdding: .day, value: -back, to: Date())!
            let c = cal.dateComponents([.year, .month, .day], from: d)
            let m = back < 7 ? minutes[6 - back] : [0, 25, 48, 66, 0, 34, 80, 55, 12, 90][back % 10]
            if m > 0 { days[String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)] = m * 60 }
        }
        serverStats = ABSListeningStats(totalTime: 412 * 3600 + 37 * 60, today: minutes[6] * 60, days: days, dayOfWeek: [:])
        log = minutes.enumerated().reversed().map { i, m in
            let date = cal.date(byAdding: .day, value: -(6 - i), to: cal.date(bySettingHour: 9, minute: 41, second: 0, of: Date())!)!
            let b = books[[0, 4, 5][i % 3]]
            return SyncLogEntry(date: date, listened: m * 60,
                                books: [.init(libraryItemId: b.id, title: b.title, listened: m * 60, position: b.duration * 0.3,
                                              finishedChapters: i == 6 ? [6] : [], isFinished: false)]
                                    // The latest sync finished The Long Field (#1 of a series) → "Up next" + "Ready to remove".
                                    + (i == 6 ? [.init(libraryItemId: books[8].id, title: books[8].title, listened: 1500,
                                                       position: books[8].duration, finishedChapters: [], isFinished: true)] : []),
                                errors: i == 2 ? ["Glass Weather: The server answered with error 503."] : [])
        }

        // Library order: a series stack and a finished book in the first row of the shelf.
        let front = [0, 8, 9, 5]
        books = front.map { books[$0] } + books.enumerated().filter { !front.contains($0.offset) }.map(\.element)
    }

    /// "The Sun Archive" → "the-sun-archive" (file names of the bundled demo art).
    static func slug(_ s: String) -> String {
        s.lowercased().split { !$0.isLetter && !$0.isNumber }.joined(separator: "-")
    }

    /// Bundled fictional demo art (`Resources/Demo/<name>.jpg`, generated for README screenshots).
    static func demoArt(_ name: String) -> NSImage? {
        let url = DeviceArt.bundle?.url(forResource: name, withExtension: "jpg", subdirectory: "Demo")
            ?? DeviceArt.bundle?.url(forResource: name, withExtension: "jpg")
        return url.flatMap { NSImage(contentsOf: $0) }
    }

    /// A drawn stand-in "photo" for one demo author, so snapshots show the photo path as well as initials.
    static func demoPortrait() -> NSImage? {
        let art = ZStack {
            LinearGradient(colors: [Color(red: 0.93, green: 0.78, blue: 0.62), Color(red: 0.55, green: 0.36, blue: 0.42)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            Circle().fill(Color(red: 1, green: 0.93, blue: 0.8).opacity(0.55)).frame(width: 150).offset(x: 70, y: -80).blur(radius: 18)
            Ellipse().fill(Color(red: 0.2, green: 0.13, blue: 0.2)).frame(width: 230, height: 150).offset(y: 150)
            Circle().fill(Color(red: 0.2, green: 0.13, blue: 0.2)).frame(width: 118).offset(y: -8)
            Capsule().fill(Color(red: 0.2, green: 0.13, blue: 0.2)).frame(width: 52, height: 70).offset(y: 60)
        }
        .frame(width: 320, height: 320)
        .clipped()
        let r = ImageRenderer(content: art)
        r.scale = 1
        return r.nsImage
    }

    /// A drawn cover for the Continue-listening book, so the hero's blurred-cover background shows in demo snapshots.
    static func demoCover(title: String, author: String) -> NSImage? {
        let art = ZStack {
            LinearGradient(stops: [.init(color: Color(red: 0.07, green: 0.04, blue: 0.12), location: 0),
                                   .init(color: Color(red: 0.31, green: 0.05, blue: 0.19), location: 0.3),
                                   .init(color: Color(red: 0.83, green: 0.08, blue: 0.25), location: 0.55),
                                   .init(color: Color(red: 1.0, green: 0.33, blue: 0.25), location: 0.78),
                                   .init(color: Color(red: 0.13, green: 0.04, blue: 0.14), location: 1)],
                           startPoint: .top, endPoint: .bottom)
            Circle().fill(LinearGradient(colors: [Color(red: 1, green: 0.96, blue: 0.79), Color(red: 1, green: 0.62, blue: 0.42)],
                                         startPoint: .top, endPoint: .bottom))
                .frame(width: 190).offset(y: 50)
            Rectangle().fill(Color(red: 0.09, green: 0.05, blue: 0.2)).frame(height: 120).offset(y: 180)
            VStack {
                Text(title.uppercased()).font(.system(size: 54, weight: .black, design: .serif))
                    .multilineTextAlignment(.center).foregroundStyle(.white)
                Spacer()
                Text(author.uppercased()).font(.system(size: 20, weight: .bold)).tracking(4).foregroundStyle(.white)
            }
            .padding(.vertical, 34).padding(.horizontal, 24)
        }
        .frame(width: 480, height: 480)
        let r = ImageRenderer(content: art)
        r.scale = 1
        return r.nsImage
    }
}
