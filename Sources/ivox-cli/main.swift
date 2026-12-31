import Foundation
import IVoxCore

// Small hardware test helper. Usage:
//   ivox-cli info  <mount>                       tracks, stats, capacity (read-only)
//   ivox-cli add   <mount> <file> <title> <book> <author> <durationMs>   add one audiobook track (backs up first)
func usage() -> Never { print("usage: ivox-cli info <mount> | add <mount> <file> <title> <book> <author> <durationMs>"); exit(2) }
let a = CommandLine.arguments
guard a.count >= 3 else { usage() }
let mount = URL(fileURLWithPath: a[2])
let backups = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Documents/iVox-ipod-backups")

do {
    let driver = try ShuffleDriver(mountURL: mount, speech: SaySpeechSynthesizer(), backupDirectory: backups)
    switch a[1] {
    case "info":
        let (total, free) = try driver.capacity()
        print("capacity: \(total / 1_000_000) MB, free \(free / 1_000_000) MB")
        let stats = Dictionary(uniqueKeysWithValues: try driver.readStats().map { ($0.path, $0) })
        for t in try driver.readTracks() {
            let s = stats[t.path]
            print("- \(t.title) | \(t.album) | \(t.artist) | \(t.durationMs) ms | audiobook=\(t.isAudiobook) | plays=\(s?.playCount ?? 0) bookmark=\(s?.bookmarkMs ?? 0) ms | \(t.path)")
        }
    case "add":
        guard a.count == 8, let ms = UInt32(a[7]) else { usage() }
        let added = try driver.addTracks([TrackToAdd(source: URL(fileURLWithPath: a[3]), title: a[4], album: a[5], artist: a[6],
                                                    trackNumber: 1, durationMs: ms, isAudiobook: true)])
        for t in added { print("added: \(t.title) -> \(t.path)") }
    default: usage()
    }
} catch {
    print("error: \(error)"); exit(1)
}
