import Foundation
import Testing
@testable import IVoxCore

private let ffmpegPath = "/opt/homebrew/bin/ffmpeg"
private let ffprobePath = "/opt/homebrew/bin/ffprobe"
private let hasFFmpeg = FileManager.default.isExecutableFile(atPath: ffmpegPath)
    && FileManager.default.isExecutableFile(atPath: ffprobePath)

/// Runs a tool synchronously (test helper only).
@discardableResult
private func run(_ exe: String, _ args: [String]) throws -> Data {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: exe)
    p.arguments = args
    let out = Pipe()
    p.standardOutput = out
    p.standardError = FileHandle.nullDevice
    try p.run()
    let data = out.fileHandleForReading.readDataToEndOfFile()
    p.waitUntilExit()
    #expect(p.terminationStatus == 0, "\(exe) \(args.joined(separator: " "))")
    return data
}

private struct Probe { var duration: Double; var codec: String; var tags: [String: String] }

private func probe(_ url: URL) throws -> Probe {
    let data = try run(ffprobePath, ["-v", "error", "-show_entries", "format=duration:format_tags:stream=codec_name",
                                     "-of", "json", url.path])
    let json = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    let format = try #require(json["format"] as? [String: Any])
    let streams = json["streams"] as? [[String: Any]] ?? []
    let tags = (format["tags"] as? [String: String] ?? [:]).reduce(into: [String: String]()) { $0[$1.key.lowercased()] = $1.value }
    return Probe(duration: Double(format["duration"] as? String ?? "") ?? -1,
                 codec: streams.first?["codec_name"] as? String ?? "", tags: tags)
}

/// Generates a sine-tone fixture of `seconds` length. `codec`: "mp3" or "aac".
private func makeTone(_ url: URL, seconds: Double, codec: String) throws {
    var args = ["-v", "error", "-y", "-f", "lavfi", "-i", "sine=frequency=440:sample_rate=44100:duration=\(seconds)"]
    if codec == "mp3" { args += ["-c:a", "libmp3lame", "-b:a", "64k", "-f", "mp3"] }
    else { args += ["-c:a", "aac", "-b:a", "64k", "-f", "mp4"] }
    try run(ffmpegPath, args + [url.path])
}

private func tempDir() throws -> URL {
    let d = FileManager.default.temporaryDirectory.appendingPathComponent("ivox-prep-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
    return d
}

private func audioFile(_ i: Int, _ name: String, _ d: Double, _ codec: String) -> ABSAudioFile {
    ABSAudioFile(ino: "\(i)", index: i, filename: name, duration: d, codec: codec, sizeBytes: 0)
}

private func chapters(_ c: [(Double, Double, String)]) -> [ABSChapter] {
    c.enumerated().map { ABSChapter(id: $0.offset, start: $0.element.0, end: $0.element.1, title: $0.element.2) }
}

@Suite(.enabled(if: hasFFmpeg, "ffmpeg/ffprobe not installed at /opt/homebrew/bin"))
struct BookPreparerTests {

    @Test func testPrepareM4bSplitsIntoTaggedM4a() async throws {
        let dir = try tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let src = dir.appendingPathComponent("book.m4b")
        try makeTone(src, seconds: 6, codec: "aac")
        let book = ABSBook(id: "li-m4b", title: "Dune", author: "Frank Herbert", duration: 6,
                           chapters: chapters([(0, 2, "Prologue"), (2, 4, "The Desert"), (4, 6, "Épilogue")]),
                           audioFiles: [audioFile(1, "book.m4b", 6, "aac")], sizeBytes: 0)
        let progressValues = ProgressLog()
        let out = try await BookPreparer(cacheDir: dir.appendingPathComponent("cache"))
            .prepare(book: book, sourceFiles: [src]) { progressValues.append($0) }

        #expect(out.count == 3)
        #expect(out.map(\.chapterIndex) == [0, 1, 2])
        #expect(out.map(\.title) == ["Prologue", "The Desert", "Épilogue"])
        for (i, ch) in out.enumerated() {
            #expect(ch.url.pathExtension == "m4a")
            let p = try probe(ch.url)
            #expect(p.codec == "aac")
            #expect(abs(p.duration - 2) <= 0.3, "chapter \(i) duration \(p.duration)")
            #expect(abs(ch.duration - p.duration) <= 0.05)
            #expect(abs(ch.bookStart - Double(i * 2)) <= 0.3)
            #expect(p.tags["album"] == "Dune")
            #expect(p.tags["artist"] == "Frank Herbert")
            #expect(p.tags["track"]?.hasPrefix("\(i + 1)") == true)
            #expect(p.tags["media_type"] == "2")   // stik = Audiobook
        }
        #expect(try probe(out[2].url).tags["title"] == "Dune – Ch 3: Épilogue")
        #expect(progressValues.values.last == 1.0)
        #expect(progressValues.values == progressValues.values.sorted())
    }

    @Test func testPrepareMp3PerChapterCopiesWholeFiles() async throws {
        let dir = try tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let srcs = try (1...3).map { i -> URL in
            let u = dir.appendingPathComponent("0\(i) - Part.mp3"); try makeTone(u, seconds: 2, codec: "mp3"); return u
        }
        let book = ABSBook(id: "li-mp3", title: "Le Tour du monde", author: "Jules Verne", duration: 6,
                           chapters: chapters([(0, 2, "Un"), (2, 4, "Deux"), (4, 6, "Trois")]),
                           audioFiles: (1...3).map { audioFile($0, "0\($0) - Part.mp3", 2, "mp3") }, sizeBytes: 0)
        let out = try await BookPreparer(cacheDir: dir.appendingPathComponent("cache"))
            .prepare(book: book, sourceFiles: srcs, progress: nil)
        #expect(out.count == 3)
        for ch in out {
            #expect(ch.url.pathExtension == "mp3")
            let p = try probe(ch.url)
            #expect(p.codec == "mp3")
            #expect(abs(p.duration - 2) <= 0.3)
            #expect(p.tags["album"] == "Le Tour du monde")
        }
        #expect(try probe(out[0].url).tags["title"] == "Le Tour du monde – Ch 1: Un")
    }

    @Test func testPrepareChapterSpanningTwoFiles() async throws {
        let dir = try tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        // apostrophe in the path exercises concat-list escaping
        let a = dir.appendingPathComponent("l'été 1.mp3"), b = dir.appendingPathComponent("l'été 2.mp3")
        try makeTone(a, seconds: 3, codec: "mp3"); try makeTone(b, seconds: 3, codec: "mp3")
        let book = ABSBook(id: "li-span", title: "Span", author: "A", duration: 6,
                           chapters: chapters([(0, 2, "One"), (2, 4.5, "Two"), (4.5, 6, "Three")]),
                           audioFiles: [audioFile(1, "l'été 1.mp3", 3, "mp3"), audioFile(2, "l'été 2.mp3", 3, "mp3")],
                           sizeBytes: 0)
        let out = try await BookPreparer(cacheDir: dir.appendingPathComponent("cache"))
            .prepare(book: book, sourceFiles: [a, b], progress: nil)
        #expect(out.count == 3)
        let durations = try out.map { try probe($0.url).duration }
        for (got, want) in zip(durations, [2.0, 2.5, 1.5]) {
            #expect(abs(got - want) <= 0.3, "got \(got) want \(want)")
        }
        #expect(abs(out[1].bookStart - 2) <= 0.3)
        #expect(abs(out[2].bookStart - 4.5) <= 0.3)
    }

    @Test func testPrepareUsesCacheOnSecondRun() async throws {
        let dir = try tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let src = dir.appendingPathComponent("book.m4b")
        try makeTone(src, seconds: 4, codec: "aac")
        let book = ABSBook(id: "li-cache", title: "Cache", author: "A", duration: 4,
                           chapters: chapters([(0, 2, "A"), (2, 4, "B")]),
                           audioFiles: [audioFile(1, "book.m4b", 4, "aac")], sizeBytes: 0)
        let prep = BookPreparer(cacheDir: dir.appendingPathComponent("cache"))
        let first = try await prep.prepare(book: book, sourceFiles: [src], progress: nil)
        let stamp = try FileManager.default.attributesOfItem(atPath: first[0].url.path)[.modificationDate] as? Date
        try await Task.sleep(for: .milliseconds(1100))
        let second = try await prep.prepare(book: book, sourceFiles: [src], progress: nil)
        #expect(second == first)
        let stamp2 = try FileManager.default.attributesOfItem(atPath: second[0].url.path)[.modificationDate] as? Date
        #expect(stamp == stamp2)

        // changing the chapters invalidates the cache
        var changed = book
        changed.chapters = chapters([(0, 1, "A"), (1, 4, "B")])
        let third = try await prep.prepare(book: changed, sourceFiles: [src], progress: nil)
        #expect(abs(third[0].duration - 1) <= 0.3)
    }

    @Test func testPrepareRejectsWrongSourceCount() async throws {
        let dir = try tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let book = ABSBook(id: "li-x", title: "X", author: "A", duration: 4, chapters: [],
                           audioFiles: [audioFile(1, "a.mp3", 2, "mp3"), audioFile(2, "b.mp3", 2, "mp3")], sizeBytes: 0)
        await #expect(throws: PrepError.sourceFilesMismatch(expected: 2, got: 1)) {
            _ = try await BookPreparer(cacheDir: dir).prepare(book: book, sourceFiles: [dir.appendingPathComponent("a.mp3")], progress: nil)
        }
    }

    @Test func testPrepareMissingFFmpegThrows() async throws {
        let dir = try tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let src = dir.appendingPathComponent("a.mp3")
        try makeTone(src, seconds: 1, codec: "mp3")
        let book = ABSBook(id: "li-y", title: "Y", author: "A", duration: 1, chapters: [],
                           audioFiles: [audioFile(1, "a.mp3", 1, "mp3")], sizeBytes: 0)
        let prep = BookPreparer(ffmpegURL: URL(fileURLWithPath: "/nonexistent/ffmpeg"), cacheDir: dir)
        await #expect(throws: PrepError.self) {
            _ = try await prep.prepare(book: book, sourceFiles: [src], progress: nil)
        }
    }

    @Test func testCompactReencodes() async throws {
        let dir = try tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let src = dir.appendingPathComponent("01.mp3")
        // stereo 128k MP3 source so -ac 1 / -b:a 64k are observable
        try run(ffmpegPath, ["-v", "error", "-y", "-f", "lavfi", "-i", "sine=frequency=440:sample_rate=44100:duration=4",
                             "-ac", "2", "-c:a", "libmp3lame", "-b:a", "128k", "-f", "mp3", src.path])
        let book = ABSBook(id: "li-compact", title: "Compact", author: "A", duration: 4,
                           chapters: chapters([(0, 2, "A"), (2, 4, "B")]),
                           audioFiles: [audioFile(1, "01.mp3", 4, "mp3")], sizeBytes: 0)
        let cache = dir.appendingPathComponent("cache")
        let original = try await BookPreparer(cacheDir: cache).prepare(book: book, sourceFiles: [src], progress: nil)
        #expect(original.allSatisfy { $0.url.pathExtension == "mp3" })

        // same cache dir: a different quality must not reuse the original's files
        let prep = BookPreparer(cacheDir: cache, quality: .compact)
        #expect(prep.quality == .compact)
        let compact = try await prep.prepare(book: book, sourceFiles: [src], progress: nil)
        #expect(compact.count == 2)
        for ch in compact {
            #expect(ch.url.pathExtension == "m4a")
            let data = try run(ffprobePath, ["-v", "error", "-select_streams", "a:0",
                                             "-show_entries", "stream=codec_name,channels,bit_rate", "-of", "json", ch.url.path])
            let json = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
            let stream = try #require((json["streams"] as? [[String: Any]])?.first)
            #expect(stream["codec_name"] as? String == "aac")
            #expect(stream["channels"] as? Int == 1)
            let rate = Int(stream["bit_rate"] as? String ?? "") ?? 0
            #expect(rate > 40_000 && rate <= 72_000, "bit_rate \(rate)")
            let p = try probe(ch.url)
            #expect(abs(p.duration - 2) <= 0.3)
            #expect(p.tags["media_type"] == "2")
        }
        // and switching back re-prepares the original copy
        let again = try await BookPreparer(cacheDir: cache).prepare(book: book, sourceFiles: [src], progress: nil)
        #expect(again.allSatisfy { $0.url.pathExtension == "mp3" })
    }

    @Test func testEstimatedBytes() {
        let book = ABSBook(id: "e", title: "E", author: "A", duration: 36_000, chapters: [], audioFiles: [],
                           sizeBytes: 500_000_000)
        #expect(BookPreparer.estimatedBytes(book, quality: .original) == 500_000_000)
        // 10 h × 8000 B/s = 288 MB, + 2 %
        #expect(BookPreparer.estimatedBytes(book, quality: .compact) == 293_760_000)
        #expect(AudioQuality(rawValue: "compact") == .compact)
    }

    @Test func testOutputFormatChoice() {
        #expect(BookPreparer.outputFormat(codecs: ["mp3"]) == .init(ext: "mp3", reencode: false))
        #expect(BookPreparer.outputFormat(codecs: ["aac"]) == .init(ext: "m4a", reencode: false))
        #expect(BookPreparer.outputFormat(codecs: ["flac"]) == .init(ext: "m4a", reencode: true))
        #expect(BookPreparer.outputFormat(codecs: ["mp3", "aac"]) == .init(ext: "m4a", reencode: true))
    }
}

/// Thread-safe collector for progress callbacks.
final class ProgressLog: @unchecked Sendable {
    private let lock = NSLock()
    private var _values: [Double] = []
    func append(_ v: Double) { lock.withLock { _values.append(v) } }
    var values: [Double] { lock.withLock { _values } }
}
