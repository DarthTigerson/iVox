import Foundation

/// A chapter as Audiobookshelf reports it (seconds from start of book).
public struct ABSChapter: Codable, Sendable, Equatable {
    public var id: Int
    public var start: Double
    public var end: Double
    public var title: String

    public init(id: Int, start: Double, end: Double, title: String) {
        self.id = id; self.start = start; self.end = end; self.title = title
    }
}

/// One audio file of a book, in playback order (`index` ascending).
public struct ABSAudioFile: Codable, Sendable, Equatable {
    public var ino: String
    public var index: Int
    public var filename: String
    public var duration: Double      // seconds
    public var codec: String         // e.g. "mp3", "aac"
    public var sizeBytes: Int64

    public init(ino: String, index: Int, filename: String, duration: Double, codec: String, sizeBytes: Int64) {
        self.ino = ino; self.index = index; self.filename = filename
        self.duration = duration; self.codec = codec; self.sizeBytes = sizeBytes
    }
}

public struct ABSLibrary: Codable, Sendable, Equatable {
    public var id: String
    public var name: String
    public var mediaType: String     // "book" | "podcast"
    public init(id: String, name: String, mediaType: String) { self.id = id; self.name = name; self.mediaType = mediaType }
}

/// A book's membership in a series. `sequence` is ABS's free-form string ("1", "2.5"), nil when unset.
public struct ABSSeriesRef: Codable, Sendable, Equatable, Hashable {
    public var name: String
    public var sequence: String?

    public init(name: String, sequence: String?) { self.name = name; self.sequence = sequence }

    /// Parses ABS's minified `seriesName` ("The Expanse #3, Other #1.5"; "Solo Series" has no sequence).
    /// The server builds it as `name #sequence` joined by ", " (server/models/Book.js `get seriesName`),
    /// so the sequence is the token after the *last* " #" of each part; a name may itself contain "#".
    public static func parse(seriesName: String) -> [ABSSeriesRef] {
        seriesName.components(separatedBy: ", ").compactMap { raw in
            let part = raw.trimmingCharacters(in: .whitespaces)
            guard !part.isEmpty else { return nil }
            if let r = part.range(of: " #", options: .backwards) {
                let seq = String(part[r.upperBound...])
                let name = part[..<r.lowerBound].trimmingCharacters(in: .whitespaces)
                if !seq.isEmpty, !seq.contains(where: \.isWhitespace), !name.isEmpty {
                    return ABSSeriesRef(name: name, sequence: seq)
                }
            }
            return ABSSeriesRef(name: part, sequence: nil)
        }
    }
}

/// A book with everything needed to prepare it for a device.
public struct ABSBook: Codable, Sendable, Equatable, Identifiable {
    public var id: String            // libraryItemId
    public var title: String
    public var author: String
    public var duration: Double      // seconds
    public var chapters: [ABSChapter]
    public var audioFiles: [ABSAudioFile]
    public var sizeBytes: Int64
    /// Series the book belongs to, in ABS order (group under the first). Empty when standalone.
    public var series: [ABSSeriesRef] = []
    public var narrators: [String] = []
    /// When the item was added to the ABS library.
    public var addedAt: Date?
    public var publishedYear: Int?

    public init(id: String, title: String, author: String, duration: Double,
                chapters: [ABSChapter], audioFiles: [ABSAudioFile], sizeBytes: Int64,
                series: [ABSSeriesRef] = [], narrators: [String] = [], addedAt: Date? = nil,
                publishedYear: Int? = nil) {
        self.id = id; self.title = title; self.author = author; self.duration = duration
        self.chapters = chapters; self.audioFiles = audioFiles; self.sizeBytes = sizeBytes
        self.series = series; self.narrators = narrators; self.addedAt = addedAt; self.publishedYear = publishedYear
    }

    /// Individual author names (ABS joins several with ", ").
    public var authorNames: [String] { ABSBook.splitNames(author) }

    static func splitNames(_ joined: String) -> [String] {
        joined.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    private enum CodingKeys: String, CodingKey {
        case id, title, author, duration, chapters, audioFiles, sizeBytes, series, narrators, addedAt, publishedYear
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        title = try c.decode(String.self, forKey: .title)
        author = try c.decode(String.self, forKey: .author)
        duration = try c.decode(Double.self, forKey: .duration)
        chapters = try c.decode([ABSChapter].self, forKey: .chapters)
        audioFiles = try c.decode([ABSAudioFile].self, forKey: .audioFiles)
        sizeBytes = try c.decode(Int64.self, forKey: .sizeBytes)
        series = try c.decodeIfPresent([ABSSeriesRef].self, forKey: .series) ?? []
        narrators = try c.decodeIfPresent([String].self, forKey: .narrators) ?? []
        addedAt = try c.decodeIfPresent(Date.self, forKey: .addedAt)
        publishedYear = try c.decodeIfPresent(Int.self, forKey: .publishedYear)
    }
}

/// An ABS collection: a named, ordered list of books.
public struct ABSCollection: Codable, Sendable, Equatable, Identifiable {
    public var id: String
    public var name: String
    public var bookIds: [String]
    public init(id: String, name: String, bookIds: [String]) { self.id = id; self.name = name; self.bookIds = bookIds }
}

/// Server-side media progress for one book.
public struct ABSProgress: Codable, Sendable, Equatable {
    public var libraryItemId: String
    public var currentTime: Double   // seconds
    public var duration: Double
    public var progress: Double      // 0...1
    public var isFinished: Bool
    public var lastUpdate: Int64     // ms since epoch

    public init(libraryItemId: String, currentTime: Double, duration: Double,
                progress: Double, isFinished: Bool, lastUpdate: Int64) {
        self.libraryItemId = libraryItemId; self.currentTime = currentTime; self.duration = duration
        self.progress = progress; self.isFinished = isFinished; self.lastUpdate = lastUpdate
    }
}

/// An offline listening session to report to ABS.
public struct ListeningSession: Codable, Sendable, Equatable {
    public var id: String            // stable UUID; same id never sent twice
    public var libraryItemId: String
    public var displayTitle: String
    public var displayAuthor: String
    public var duration: Double      // book duration, seconds
    public var startTime: Double     // book position at start, seconds
    public var currentTime: Double   // book position at end, seconds
    public var timeListening: Double // seconds
    public var date: Date            // sync time (iPods don't log when you listened)

    public init(id: String, libraryItemId: String, displayTitle: String, displayAuthor: String,
                duration: Double, startTime: Double, currentTime: Double, timeListening: Double, date: Date) {
        self.id = id; self.libraryItemId = libraryItemId; self.displayTitle = displayTitle
        self.displayAuthor = displayAuthor; self.duration = duration; self.startTime = startTime
        self.currentTime = currentTime; self.timeListening = timeListening; self.date = date
    }
}

/// Server listening stats (`/api/me/listening-stats`). `days` maps "yyyy-MM-dd" (server local date) → seconds.
public struct ABSListeningStats: Codable, Sendable, Equatable {
    public var totalTime: Double
    public var today: Double
    public var days: [String: Double]
    public var dayOfWeek: [String: Double]

    public init(totalTime: Double, today: Double, days: [String: Double], dayOfWeek: [String: Double]) {
        self.totalTime = totalTime; self.today = today; self.days = days; self.dayOfWeek = dayOfWeek
    }

    private enum CodingKeys: String, CodingKey { case totalTime, today, days, dayOfWeek }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        totalTime = try c.decodeIfPresent(Double.self, forKey: .totalTime) ?? 0
        today = try c.decodeIfPresent(Double.self, forKey: .today) ?? 0
        days = try c.decodeIfPresent([String: Double].self, forKey: .days) ?? [:]
        dayOfWeek = try c.decodeIfPresent([String: Double].self, forKey: .dayOfWeek) ?? [:]
    }
}

/// An ABS author (`GET /api/libraries/:id/authors`). Narrators have no ABS entity; only authors do.
public struct ABSAuthor: Codable, Sendable, Equatable, Identifiable {
    public var id: String
    public var name: String
    /// Biography from ABS metadata (nil when unset or blank).
    public var description: String?
    /// Server-side path of the photo; nil means the author has none (`/api/authors/:id/image` would 404).
    public var imagePath: String?
    public var numBooks: Int?

    public init(id: String, name: String, description: String?, imagePath: String?, numBooks: Int?) {
        self.id = id; self.name = name; self.description = description; self.imagePath = imagePath; self.numBooks = numBooks
    }

    private enum CodingKeys: String, CodingKey { case id, name, description, imagePath, numBooks }

    /// Only `id` and `name` are required; every other field is dropped when null, blank or of the wrong type.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        func text(_ key: CodingKeys) -> String? {
            guard let s = (try? c.decodeIfPresent(String.self, forKey: key)) ?? nil else { return nil }
            let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
            return t.isEmpty ? nil : t
        }
        description = text(.description)
        imagePath = text(.imagePath)
        numBooks = (try? c.decodeIfPresent(Int.self, forKey: .numBooks)) ?? nil
    }
}
