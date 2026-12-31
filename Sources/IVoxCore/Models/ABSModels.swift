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

/// A book with everything needed to prepare it for a device.
public struct ABSBook: Codable, Sendable, Equatable, Identifiable {
    public var id: String            // libraryItemId
    public var title: String
    public var author: String
    public var duration: Double      // seconds
    public var chapters: [ABSChapter]
    public var audioFiles: [ABSAudioFile]
    public var sizeBytes: Int64

    public init(id: String, title: String, author: String, duration: Double,
                chapters: [ABSChapter], audioFiles: [ABSAudioFile], sizeBytes: Int64) {
        self.id = id; self.title = title; self.author = author; self.duration = duration
        self.chapters = chapters; self.audioFiles = audioFiles; self.sizeBytes = sizeBytes
    }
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
