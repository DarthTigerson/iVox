import Foundation
import IVoxCore

/// Human text for a sync log entry, shared by On iPod, Sync and the menu bar.
extension SyncLogEntry {
    /// "+42 min listened · Chapter 7 finished"
    var headline: String {
        var parts: [String] = []
        parts.append(listened >= 30 ? "+\(Format.listened(listened)) listened" : "No new listening")
        let finishedBooks = books.filter(\.isFinished)
        let chapters = books.flatMap(\.finishedChapters)
        if finishedBooks.count == 1 {
            parts.append("Finished \(finishedBooks[0].title)")
        } else if finishedBooks.count > 1 {
            parts.append("\(finishedBooks.count) books finished")
        } else if chapters.count == 1 {
            parts.append("Chapter \(chapters[0] + 1) finished")
        } else if chapters.count > 1 {
            parts.append("\(chapters.count) chapters finished")
        }
        return parts.joined(separator: " · ")
    }

    /// "Pushed to Audiobookshelf · 9:41 AM" or "2 problems · 9:41 AM"
    var subline: String {
        let time = date.formatted(date: .omitted, time: .shortened)
        if errors.isEmpty { return "Pushed to Audiobookshelf · \(time)" }
        return "\(errors.count) problem\(errors.count == 1 ? "" : "s") · \(time)"
    }

    /// One line per book: "The Sun Archive — +12 min, chapters 6–7 finished"
    func line(for book: Book) -> String {
        var s = book.listened >= 30 ? "+\(Format.listened(book.listened))" : "no new listening"
        if book.isFinished { s += ", finished" }
        else if !book.finishedChapters.isEmpty {
            let ch = book.finishedChapters.sorted().map { String($0 + 1) }
            s += ch.count == 1 ? ", chapter \(ch[0]) finished" : ", chapters \(ch.joined(separator: ", ")) finished"
        }
        return s
    }
}

extension BookOnDevice {
    /// 0-based chapter the iPod is in at `position` seconds.
    func chapterIndex(at position: Double) -> Int {
        chapters.lastIndex { position >= $0.bookStart } ?? 0
    }
}
