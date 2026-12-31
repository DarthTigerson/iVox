import Foundation

enum Format {
    /// "288 MB", "1.12 GB" (decimal units, like Finder).
    static func bytes(_ n: Int64) -> String {
        let f = ByteCountFormatter()
        f.countStyle = .file
        f.allowedUnits = [.useMB, .useGB]
        return f.string(fromByteCount: n)
    }

    /// "7h 12m", "42m", "0m".
    static func duration(_ seconds: Double) -> String {
        let total = Int((max(0, seconds) / 60).rounded())
        let h = total / 60, m = total % 60
        if h == 0 { return "\(m)m" }
        return m == 0 ? "\(h)h" : "\(h)h \(m)m"
    }

    /// "+42 min listened" style minutes ("42 min", "1 h 5 min").
    static func listened(_ seconds: Double) -> String {
        let total = Int((max(0, seconds) / 60).rounded())
        if total < 60 { return "\(total) min" }
        return total % 60 == 0 ? "\(total / 60) h" : "\(total / 60) h \(total % 60) min"
    }

    /// "Today, 9:41 AM", "Yesterday, 8:02 PM", "Mon 30 Dec, 7:15 PM".
    static func syncDate(_ d: Date, now: Date = Date()) -> String {
        let cal = Calendar.current
        let time = d.formatted(date: .omitted, time: .shortened)
        if cal.isDateInToday(d) { return "Today, \(time)" }
        if cal.isDateInYesterday(d) { return "Yesterday, \(time)" }
        return d.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)) + ", " + time
    }
}
