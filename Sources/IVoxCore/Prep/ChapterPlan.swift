import Foundation

/// A piece of one source file, in seconds within that file.
public struct ChapterSegment: Sendable, Equatable {
    public var fileIndex: Int    // position in the book's audio files sorted by `ABSAudioFile.index`
    public var start: Double
    public var end: Double
    public init(fileIndex: Int, start: Double, end: Double) {
        self.fileIndex = fileIndex; self.start = start; self.end = end
    }
    public var duration: Double { end - start }
}

/// One output file (= one chapter) on the device.
public struct ChapterPlanItem: Sendable, Equatable {
    public var chapterIndex: Int          // 0-based position in the plan
    public var title: String
    public var bookStart: Double          // where this file's audio starts in the book, seconds
    public var duration: Double
    public var segments: [ChapterSegment] // 1 = simple cut, >1 = concat
    public var isWholeFile: Bool          // single segment covering a whole file → copy as-is

    public init(chapterIndex: Int, title: String, bookStart: Double, duration: Double,
                segments: [ChapterSegment], isWholeFile: Bool) {
        self.chapterIndex = chapterIndex; self.title = title; self.bookStart = bookStart
        self.duration = duration; self.segments = segments; self.isWholeFile = isWholeFile
    }
}

/// Maps ABS chapters onto the book's audio files.
///
/// Rules:
/// - Files are taken in `index` order and laid end to end (book time).
/// - No chapters → one item per file, titled by filename without extension.
/// - Otherwise each chapter becomes one item made of the file pieces it overlaps. Chapter and file
///   boundaries within `tolerance` (0.5 s) of each other are treated as equal: slivers shorter than
///   that are dropped and cuts that close to a file edge are snapped to it, so a chapter that matches
///   a file "lines up" and is copied whole.
/// - The first chapter is extended to the start and the last to the end of the audio so nothing is lost;
///   chapters starting past the end of the audio are dropped.
public enum ChapterPlanner {
    public static let tolerance: Double = 0.5

    public static func plan(for book: ABSBook) -> [ChapterPlanItem] {
        let files = book.audioFiles.sorted { $0.index < $1.index }
        guard !files.isEmpty else { return [] }

        var offsets: [Double] = []
        var total = 0.0
        for f in files { offsets.append(total); total += f.duration }

        if book.chapters.isEmpty {
            return files.enumerated().map { i, f in
                ChapterPlanItem(chapterIndex: i, title: (f.filename as NSString).deletingPathExtension,
                                bookStart: offsets[i], duration: f.duration,
                                segments: [ChapterSegment(fileIndex: i, start: 0, end: f.duration)],
                                isWholeFile: true)
            }
        }

        let chapters = book.chapters.sorted { $0.start < $1.start }.filter { $0.start < total - tolerance }
        var items: [ChapterPlanItem] = []
        for (ci, ch) in chapters.enumerated() {
            let start = ci == 0 ? 0 : max(0, ch.start)
            let end = ci == chapters.count - 1 ? total : min(ch.end, total)
            guard end > start else { continue }

            var pieces: [ChapterSegment] = []
            for (fi, f) in files.enumerated() {
                let fs = offsets[fi], fe = fs + f.duration
                let lo = max(start, fs), hi = min(end, fe)
                guard hi > lo else { continue }
                var seg = ChapterSegment(fileIndex: fi, start: lo - fs, end: hi - fs)
                if seg.start <= tolerance { seg.start = 0 }
                if seg.end >= f.duration - tolerance { seg.end = f.duration }
                pieces.append(seg)
            }
            var segments = pieces.filter { $0.duration >= tolerance }
            if segments.isEmpty, let longest = pieces.max(by: { $0.duration < $1.duration }) {
                segments = [longest]
            }
            guard let first = segments.first else { continue }

            let whole = segments.count == 1 && first.start == 0 && first.end == files[first.fileIndex].duration
            let index = items.count
            let title = ch.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Chapter \(index + 1)" : ch.title
            items.append(ChapterPlanItem(chapterIndex: index, title: title,
                                         bookStart: offsets[first.fileIndex] + first.start,
                                         duration: segments.reduce(0) { $0 + $1.duration },
                                         segments: segments, isWholeFile: whole))
        }
        return items
    }
}
