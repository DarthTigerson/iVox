import Foundation

/// One prepared chapter file, ready to copy to the device.
public struct PreparedChapter: Sendable, Equatable, Codable {
    public var chapterIndex: Int
    public var title: String       // chapter title (the file's title tag is "Book – Ch N: title")
    public var url: URL
    public var bookStart: Double   // seconds into the book where this file starts
    public var duration: Double    // measured duration of the output file, seconds

    public init(chapterIndex: Int, title: String, url: URL, bookStart: Double, duration: Double) {
        self.chapterIndex = chapterIndex; self.title = title; self.url = url
        self.bookStart = bookStart; self.duration = duration
    }
}

/// How chapters are encoded for the device. `.original` keeps the source audio (stream copy);
/// `.compact` re-encodes everything to 64 kbps mono AAC (`.m4a`) so more books fit on a 2 GB shuffle.
public enum AudioQuality: String, Codable, Sendable, CaseIterable {
    case original, compact
}

/// Turns an ABS book into one tagged audio file per chapter using ffmpeg.
///
/// - MP3 → `.mp3`, AAC → `.m4a`, both stream-copied (`-c:a copy`, never re-encoded).
///   Any other codec (or a chapter mixing codecs) is re-encoded to AAC, since the shuffle plays MP3/AAC only.
///   With `quality: .compact` every chapter is re-encoded to 64 kbps mono AAC `.m4a` instead.
/// - Every chapter goes through ffmpeg's concat demuxer with `inpoint`/`outpoint`, which covers whole-file
///   copies, single cuts and multi-file joins with one code path. Cover art / other streams are dropped.
/// - Tags: title "Book – Ch N: Name", album = book, artist/album_artist = author, track = N/total,
///   genre "Audiobook"; `.m4a` also gets `media_type=2` (iTunes stik = Audiobook) and uses the `ipod` muxer.
/// - Output: `cacheDir/<book id>/NNN.<ext>` plus `manifest.json`; an unchanged book + sources is reused.
public struct BookPreparer: Sendable {
    public let ffmpegURL: URL
    public let cacheDir: URL
    public let quality: AudioQuality
    static let reencodeBitrate = "96k"
    static let compactBitrate = "64k"
    /// Compact output bytes per second of audio (64 kbit/s).
    static let compactBytesPerSecond: Double = 8000
    static let formatVersion = 1

    public init(ffmpegURL: URL = URL(fileURLWithPath: "/opt/homebrew/bin/ffmpeg"), cacheDir: URL,
                quality: AudioQuality = .original) {
        self.ffmpegURL = ffmpegURL; self.cacheDir = cacheDir; self.quality = quality
    }

    /// Expected size on the device: the source size for `.original`, duration × 8 KB/s + 2 % container
    /// overhead for `.compact`.
    public static func estimatedBytes(_ book: ABSBook, quality: AudioQuality) -> Int64 {
        switch quality {
        case .original: book.sizeBytes
        case .compact: Int64((max(0, book.duration) * compactBytesPerSecond * 1.02).rounded())
        }
    }

    /// Default cache location: `~/Library/Caches/iVox/books`.
    public static var defaultCacheDir: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("iVox/books", isDirectory: true)
    }

    struct OutputFormat: Equatable { var ext: String; var reencode: Bool }

    static func outputFormat(codecs: Set<String>) -> OutputFormat {
        let c = Set(codecs.map { $0.lowercased() })
        if c == ["mp3"] { return .init(ext: "mp3", reencode: false) }
        if c == ["aac"] { return .init(ext: "m4a", reencode: false) }
        return .init(ext: "m4a", reencode: true)
    }

    /// The folder this book's prepared files live in.
    public func bookDirectory(for book: ABSBook) -> URL {
        let safe = book.id.map { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" ? $0 : "_" }
        return cacheDir.appendingPathComponent(String(safe), isDirectory: true)
    }

    /// sourceFiles are local audio files in ABSAudioFile.index order.
    public func prepare(book: ABSBook, sourceFiles: [URL],
                        progress: (@Sendable (Double) -> Void)?) async throws -> [PreparedChapter] {
        let files = book.audioFiles.sorted { $0.index < $1.index }
        guard files.count == sourceFiles.count else {
            throw PrepError.sourceFilesMismatch(expected: files.count, got: sourceFiles.count)
        }
        let ff = FFmpeg(ffmpegURL: ffmpegURL)
        guard FileManager.default.isExecutableFile(atPath: ffmpegURL.path) else {
            throw PrepError.toolNotFound(ffmpegURL.path)
        }
        let plan = ChapterPlanner.plan(for: book)
        let dir = bookDirectory(for: book)
        let fm = FileManager.default
        let key = cacheKey(book: book, plan: plan, sources: sourceFiles)

        if let cached = loadManifest(dir: dir, key: key) {
            progress?(1.0)
            return cached
        }
        try? fm.removeItem(at: dir)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)

        var result: [PreparedChapter] = []
        for item in plan {
            try Task.checkCancellation()
            let n = item.chapterIndex + 1
            let format = quality == .compact
                ? OutputFormat(ext: "m4a", reencode: true)
                : Self.outputFormat(codecs: Set(item.segments.map { files[$0.fileIndex].codec }))
            let out = dir.appendingPathComponent(String(format: "%03d.%@", n, format.ext))
            let list = dir.appendingPathComponent(String(format: "%03d.concat.txt", n))
            try concatList(item.segments, files: files, sources: sourceFiles)
                .write(to: list, atomically: true, encoding: .utf8)
            defer { try? fm.removeItem(at: list) }

            var args = ["-f", "concat", "-safe", "0", "-i", list.path,
                        "-map", "0:a:0", "-vn", "-sn", "-dn", "-map_metadata", "-1", "-map_chapters", "-1"]
            switch (quality, format.reencode) {
            case (.compact, _): args += ["-c:a", "aac", "-b:a", Self.compactBitrate, "-ac", "1"]
            case (.original, true): args += ["-c:a", "aac", "-b:a", Self.reencodeBitrate]
            case (.original, false): args += ["-c:a", "copy"]
            }
            let tags: [(String, String)] = [
                ("title", "\(book.title) – Ch \(n): \(item.title)"),
                ("album", book.title),
                ("artist", book.author),
                ("album_artist", book.author),
                ("track", "\(n)/\(plan.count)"),
                ("genre", "Audiobook"),
            ]
            for (k, v) in tags { args += ["-metadata", "\(k)=\(v)"] }
            if format.ext == "mp3" {
                args += ["-id3v2_version", "3", "-f", "mp3"]
            } else {
                args += ["-metadata", "media_type=2", "-movflags", "+faststart", "-f", "ipod"]
            }
            try await ff.run(args + [out.path])

            let measured = (try? await ff.duration(of: out)) ?? item.duration
            result.append(PreparedChapter(chapterIndex: item.chapterIndex, title: item.title, url: out,
                                          bookStart: item.bookStart, duration: measured))
            progress?(Double(result.count) / Double(plan.count))
        }
        saveManifest(dir: dir, key: key, chapters: result)
        return result
    }

    // MARK: Helpers

    private func concatList(_ segments: [ChapterSegment], files: [ABSAudioFile], sources: [URL]) -> String {
        var lines = ["ffconcat version 1.0"]
        for s in segments {
            lines.append("file \(FFmpeg.concatQuote(sources[s.fileIndex].path))")
            let whole = files[s.fileIndex].duration
            if s.start > 0 { lines.append("inpoint \(Self.ts(s.start))") }
            if s.end < whole { lines.append("outpoint \(Self.ts(s.end))") }
        }
        return lines.joined(separator: "\n") + "\n"
    }

    private static func ts(_ seconds: Double) -> String { String(format: "%.3f", seconds) }

    private struct Manifest: Codable { var key: String; var chapters: [PreparedChapter] }

    private func cacheKey(book: ABSBook, plan: [ChapterPlanItem], sources: [URL]) -> String {
        let fm = FileManager.default
        let src = sources.map { u -> String in
            let a = try? fm.attributesOfItem(atPath: u.path)
            let size = (a?[.size] as? NSNumber)?.int64Value ?? -1
            let mtime = (a?[.modificationDate] as? Date)?.timeIntervalSince1970 ?? -1
            return "\(u.path)|\(size)|\(mtime)"
        }
        // quality only joins the key when not .original, so existing caches stay valid
        let q = quality == .original ? "" : "|q=\(quality.rawValue)"
        return "v\(Self.formatVersion)\(q)|\(book.title)|\(book.author)|\(plan)|\(src)"
    }

    private func loadManifest(dir: URL, key: String) -> [PreparedChapter]? {
        guard let data = try? Data(contentsOf: dir.appendingPathComponent("manifest.json")),
              let m = try? JSONDecoder().decode(Manifest.self, from: data), m.key == key,
              m.chapters.allSatisfy({ FileManager.default.fileExists(atPath: $0.url.path) })
        else { return nil }
        return m.chapters
    }

    private func saveManifest(dir: URL, key: String, chapters: [PreparedChapter]) {
        if let data = try? JSONEncoder().encode(Manifest(key: key, chapters: chapters)) {
            try? data.write(to: dir.appendingPathComponent("manifest.json"), options: .atomic)
        }
    }
}
