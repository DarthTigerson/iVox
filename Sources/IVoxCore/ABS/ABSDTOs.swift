import Foundation

// Wire formats of the Audiobookshelf server (advplyr/audiobookshelf, master as of 2026-12).
// Sources:
//   POST /login                 server/Auth.js            -> getUserLoginResponsePayload: { user: { ..., accessToken, refreshToken } }
//                               (servers before the JWT change, < 2.26, return `user.token` instead)
//   GET  /api/libraries         LibraryController.findAll -> { libraries: [Library.toOldJSON()] }
//   GET  /api/libraries/:id/items LibraryController.getLibraryItems -> { results: [LibraryItem.toOldJSONMinified()], total, ... }
//   GET  /api/items/:id?expanded=1 LibraryItemController.findOne -> LibraryItem.toOldJSONExpanded()
//   GET  /api/libraries/:id/authors LibraryController.getAuthors -> { authors: [Author.toJSON() + numBooks] }
//   GET  /api/authors/:id       AuthorController.findOne -> Author.toJSON(); /image 404s without imagePath
//   GET  /api/me/progress/:id   MeController.getMediaProgress -> MediaProgress.getOldMediaProgress() or 404
//   POST /api/session/local     SessionController.syncLocal -> PlaybackSessionManager.syncLocalSession
// Everything except identifiers is decoded leniently: ABS leaves many fields null.

/// Access token (send as `Authorization: Bearer`) plus, on JWT servers, a refresh token.
public struct ABSAuthTokens: Sendable, Equatable, Codable {
    public var accessToken: String
    public var refreshToken: String?
    public init(accessToken: String, refreshToken: String?) {
        self.accessToken = accessToken; self.refreshToken = refreshToken
    }
}

struct LoginResponseDTO: Decodable {
    struct User: Decodable {
        var accessToken: String?
        var refreshToken: String?
        var token: String?   // legacy (pre-JWT) servers
    }
    var user: User
}

struct LibrariesResponseDTO: Decodable {
    struct Library: Decodable {
        var id: String
        var name: String
        var mediaType: String
    }
    var libraries: [Library]
}

struct LibraryItemsResponseDTO: Decodable {
    var results: [LibraryItemDTO]
    var total: Int?
}

struct LibraryItemDTO: Decodable {
    struct Media: Decodable {
        struct Metadata: Decodable {
            struct Author: Decodable { var name: String }
            struct Series: Decodable { var name: String?; var sequence: String? }
            var title: String?
            var authorName: String?
            var authors: [Author]?
            var seriesName: String?   // minified + expanded: "Name #seq, Other #2"
            var series: [Series]?     // expanded only: [{id, name, sequence}]
            var narratorName: String? // minified: "A, B"
            var narrators: [String]?  // expanded
            var publishedYear: String?
        }
        var metadata: Metadata
        var duration: Double?
        var size: Int64?
        var chapters: [ChapterDTO]?
        var audioFiles: [AudioFileDTO]?
    }
    var id: String
    var mediaType: String?
    var size: Int64?
    var addedAt: Double?          // ms since epoch
    var media: Media
}

struct CollectionsResponseDTO: Decodable {
    struct Collection: Decodable {
        struct Book: Decodable { var id: String }
        var id: String
        var name: String
        var books: [Book]?
    }
    var results: [Collection]
}

/// GET /api/libraries/:id/authors (LibraryController.getAuthors -> `{ authors: [...] }`); older or proxied
/// servers may say `results`. Entries that don't decode (no id or name) are skipped, not fatal.
struct AuthorsResponseDTO: Decodable {
    struct Lossy: Decodable {
        var author: ABSAuthor?
        init(from decoder: Decoder) throws { author = try? ABSAuthor(from: decoder) }
    }
    var authors: [ABSAuthor]

    private enum CodingKeys: String, CodingKey { case authors, results }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let list = try c.decodeIfPresent([Lossy].self, forKey: .authors) ?? c.decodeIfPresent([Lossy].self, forKey: .results) ?? []
        authors = list.compactMap(\.author)
    }
}

struct ChapterDTO: Decodable {
    var id: Int
    var start: Double
    var end: Double
    var title: String?
}

struct AudioFileDTO: Decodable {
    struct FileMetadata: Decodable {
        var filename: String?
        var size: Int64?
    }
    var index: Int
    var ino: String
    var metadata: FileMetadata
    var duration: Double?
    var codec: String?
    var exclude: Bool?
}

struct MediaProgressDTO: Decodable {
    var libraryItemId: String?
    var episodeId: String?
    var currentTime: Double?
    var duration: Double?
    var progress: Double?
    var isFinished: Bool?
    var lastUpdate: Int64?
}

/// GET /api/me (MeController.getCurrentUser -> User.toOldJSONForBrowser): only the progress list is used.
struct MeResponseDTO: Decodable {
    var mediaProgress: [MediaProgressDTO]?
}

struct ProgressUpdateDTO: Encodable {
    var currentTime: Double
    var duration: Double
    var progress: Double
    var isFinished: Bool
}

/// Body of POST /api/session/local. Shape follows PlaybackSession.toJSON() as the mobile app sends it.
struct LocalSessionDTO: Encodable {
    struct DeviceInfo: Encodable {
        var deviceId: String
        var clientName: String
        var clientVersion: String
        var manufacturer: String
        var model: String
        var deviceName: String
    }
    var id: String
    var libraryItemId: String
    var mediaType: String
    var displayTitle: String
    var displayAuthor: String
    var duration: Double
    var playMethod: Int        // PlayMethod.LOCAL = 3 (server/utils/constants.js)
    var mediaPlayer: String
    var timeListening: Double
    var startTime: Double
    var currentTime: Double
    var startedAt: Int64       // ms since epoch
    var updatedAt: Int64       // ms since epoch
    var date: String           // "YYYY-MM-DD"
    var dayOfWeek: String      // "Monday" ...
    var deviceInfo: DeviceInfo
}

extension LibraryItemDTO {
    func toBook() -> ABSBook {
        let files = (media.audioFiles ?? [])
            .filter { $0.exclude != true }
            .sorted { $0.index < $1.index }
            .map { f in
                ABSAudioFile(ino: f.ino, index: f.index, filename: f.metadata.filename ?? "",
                             duration: f.duration ?? 0, codec: f.codec ?? "", sizeBytes: f.metadata.size ?? 0)
            }
        let chapters = (media.chapters ?? [])
            .sorted { $0.start < $1.start }
            .map { ABSChapter(id: $0.id, start: $0.start, end: $0.end, title: $0.title ?? "") }
        let author = media.metadata.authorName
            ?? media.metadata.authors?.map(\.name).joined(separator: ", ")
            ?? ""
        let size = media.size ?? size ?? files.reduce(0) { $0 + $1.sizeBytes }
        let m = media.metadata
        let series = m.series.map { list in
            list.compactMap { s -> ABSSeriesRef? in
                guard let name = s.name, !name.isEmpty else { return nil }
                let seq = s.sequence?.trimmingCharacters(in: .whitespaces)
                return ABSSeriesRef(name: name, sequence: seq?.isEmpty == false ? seq : nil)
            }
        } ?? ABSSeriesRef.parse(seriesName: m.seriesName ?? "")
        return ABSBook(id: id, title: m.title ?? "", author: author,
                       duration: media.duration ?? files.reduce(0) { $0 + $1.duration },
                       chapters: chapters, audioFiles: files, sizeBytes: size, series: series,
                       narrators: m.narrators ?? ABSBook.splitNames(m.narratorName ?? ""),
                       addedAt: addedAt.map { Date(timeIntervalSince1970: $0 / 1000) },
                       publishedYear: m.publishedYear.flatMap { Int($0.prefix(4)) })
    }
}
