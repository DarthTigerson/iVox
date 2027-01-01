import Foundation
import IVoxCore

/// Sidebar destinations.
enum Screen: String, Hashable, CaseIterable, Identifiable {
    case library, sync, stats, onIPod, server
    var id: String { rawValue }

    /// Rows in the sidebar's nav list. Stats and Server are reached through the blocks pinned at the bottom.
    static let navItems: [Screen] = [.library, .onIPod, .sync]

    var title: String {
        switch self {
        case .server: "Server"
        case .library: "Library"
        case .onIPod: "On iPod"
        case .sync: "Sync history"
        case .stats: "Listening stats"
        }
    }

    var symbol: String {
        switch self {
        case .server: "server.rack"
        case .library: "books.vertical"
        case .onIPod: "ipodshuffle.gen4"
        case .sync: "arrow.triangle.2.circlepath"
        case .stats: "chart.bar.xaxis"
        }
    }
}

/// How the Library shelf is browsed (the segmented control in the filter bar).
enum LibraryScope: String, CaseIterable, Identifiable {
    case all, books, series, collections, authors, narrators
    var id: String { rawValue }
    var title: String {
        switch self {
        case .all: "All"
        case .books: "Books"
        case .series: "Series"
        case .collections: "Collections"
        case .authors: "Authors"
        case .narrators: "Narrators"
        }
    }
}

/// A page inside the Library showing one group's books (nil = the shelf).
enum LibraryDetail: Hashable {
    case series(String)
    case collection(String)   // collection id
    case author(String)
    case narrator(String)

    var isAuthor: Bool { if case .author = self { true } else { false } }

    var kindTitle: String {
        switch self {
        case .series: "Series"
        case .collection: "Collection"
        case .author: "Author"
        case .narrator: "Narrator"
        }
    }
}

/// Where the connection to Audiobookshelf stands.
enum AuthState: Equatable {
    case signedOut
    case connecting
    case signedIn
    /// Token expired with no way to refresh, or the server rejected it.
    case needsSignIn(String)
    /// Signed in, but the server can't be reached right now.
    case unreachable(String)

    var isSignedIn: Bool {
        switch self {
        case .signedIn, .unreachable: true
        default: false
        }
    }
}

/// The connected iPod as the app shows it.
struct DeviceStatus: Equatable {
    var mountURL: URL
    var name: String
    var kind: DeviceKind
    var totalBytes: Int64
    var freeBytes: Int64
    var books: [BookOnDevice]
    /// Position (seconds) the iPod holds for each book: the last sync/add, plus listening on the iPod since.
    var positions: [String: Double]

    var usedBytes: Int64 { max(0, totalBytes - freeBytes) }
    var usedFraction: Double { totalBytes > 0 ? Double(usedBytes) / Double(totalBytes) : 0 }
    func contains(_ bookId: String) -> Bool { books.contains { $0.libraryItemId == bookId } }
}

/// Progress of putting one book on the iPod.
enum InstallPhase: Equatable {
    case queued
    case downloading(Double)
    case preparing(Double)
    case copying
    case failed(String)

    var label: String {
        switch self {
        case .queued: "Waiting…"
        case .downloading(let p): "Downloading · \(Int(p * 100))%"
        case .preparing(let p): "Converting chapters · \(Int(p * 100))%"
        case .copying: "Copying to iPod…"
        case .failed(let m): "Failed: \(m)"
        }
    }

    /// 0...1 overall, nil when indeterminate.
    var fraction: Double? {
        switch self {
        case .queued, .failed: nil
        case .downloading(let p): p * 0.5
        case .preparing(let p): 0.5 + p * 0.4
        case .copying: 0.95
        }
    }

    var isActive: Bool { if case .failed = self { false } else { true } }
}

/// Why a book can't be added right now (nil = it can).
enum AddBlocker: Equatable {
    case notSignedIn, noDevice, onDevice, installing, tooBig(needed: Int64, free: Int64)

    var reason: String {
        switch self {
        case .notSignedIn: "Sign in to Audiobookshelf first"
        case .noDevice: "Connect your iPod to add books"
        case .onDevice: "Already on your iPod"
        case .installing: "Being added"
        case .tooBig(let needed, let free): "Needs \(Format.bytes(needed)), only \(Format.bytes(free)) free"
        }
    }
}
