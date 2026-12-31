import Foundation

/// Best-effort, READ-ONLY reader of track names from an iTunesDB written by Apple Music / iTunes.
/// The shuffle firmware plays from iTunesSD only; iTunesDB is just where Apple keeps titles,
/// so we use it to name tracks iVox didn't add. Never throws: unreadable → empty.
///
/// Source: libgpod itdb_itunesdb.c / ipodlinux "ITunesDB" (mhbd → mhsd type 1 → mhlt → mhit → mhod).
/// mhit +0x70 u64 dbid (matches rths dbid on the real fixture). String mhod: +0x0C type
/// (1 title, 3 album, 4 artist), +0x18 encoding (2 = UTF-8, else UTF-16LE), +0x1C byte length, text at +0x28.
enum ITunesDBMetadata {
    struct Names: Equatable { var title = ""; var album = ""; var artist = "" }

    static func read(_ data: Data) -> [UInt64: Names] {
        (try? parse(LEReader(data, what: "iTunesDB"))) ?? [:]
    }

    private static func parse(_ r: LEReader) throws -> [UInt64: Names] {
        guard try r.tag(0) == "mhbd" else { return [:] }
        var out: [UInt64: Names] = [:]
        var o = Int(try r.u32(4))
        let end = min(r.count, Int(try r.u32(8)))
        while o + 16 <= end, try r.tag(o) == "mhsd" {
            let total = Int(try r.u32(o + 8))
            guard total > 0 else { break }
            if try r.u32(o + 12) == 1 {
                let mhlt = o + Int(try r.u32(o + 4))
                guard try r.tag(mhlt) == "mhlt" else { break }
                let count = Int(try r.u32(mhlt + 8))
                var it = mhlt + Int(try r.u32(mhlt + 4))
                for _ in 0..<count {
                    guard try r.tag(it) == "mhit" else { break }
                    let hl = Int(try r.u32(it + 4)), tl = Int(try r.u32(it + 8))
                    let dbid = try r.u64(it + 0x70)
                    var names = Names()
                    var m = it + hl
                    while m + 0x28 <= it + tl, try r.tag(m) == "mhod" {
                        let ml = Int(try r.u32(m + 8))
                        guard ml > 0 else { break }
                        let type = try r.u32(m + 12)
                        if type == 1 || type == 3 || type == 4 {
                            let enc = try r.u32(m + 0x18)
                            let raw = try r.bytes(m + 0x28, Int(try r.u32(m + 0x1C)))
                            let s = String(data: raw, encoding: enc == 2 ? .utf8 : .utf16LittleEndian) ?? ""
                            switch type {
                            case 1: names.title = s
                            case 3: names.album = s
                            default: names.artist = s
                            }
                        }
                        m += ml
                    }
                    out[dbid] = names
                    it += tl
                }
            }
            o += total
        }
        return out
    }
}
