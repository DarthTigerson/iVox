import Foundation

/// Turns text into a VoiceOver clip. Injected so tests don't run real speech.
public protocol SpeechSynthesizer: Sendable {
    func synthesize(_ text: String, to url: URL) throws
}

/// macOS `say`, writing the format the shuffle's own clips use
/// (iPod_Control/Speakable/Messages/*.wav on the real device: WAVE, mono, 22 050 Hz, signed 16-bit LE).
public struct SaySpeechSynthesizer: SpeechSynthesizer {
    public var sayURL: URL
    public var voice: String?

    public init(sayURL: URL = URL(fileURLWithPath: "/usr/bin/say"), voice: String? = nil) {
        self.sayURL = sayURL; self.voice = voice
    }

    public func synthesize(_ text: String, to url: URL) throws {
        let p = Process()
        p.executableURL = sayURL
        var args = ["-o", url.path, "--file-format=WAVE", "--data-format=LEI16@22050"]
        if let voice { args += ["-v", voice] }
        p.arguments = args + ["--", text]
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { throw DeviceError.io("say failed to start: \(error.localizedDescription)") }
        p.waitUntilExit()
        guard p.terminationStatus == 0 else { throw DeviceError.io("say exited with \(p.terminationStatus)") }
    }
}

/// VoiceOver clip locations. File name = the record's dbid (u64, as stored little-endian in iTunesSD)
/// printed as 16 hex digits + ".wav", in Speakable/Tracks (rths dbid) or Speakable/Playlists (lphs dbid).
/// Source: nims11/IPod-Shuffle-4g `text_to_speech` (hex of reversed dbid bytes); libgpod
/// write_rths/write_lphs comments ("Voiceover Filename also dbid"). FAT is case-insensitive.
public enum Speakable {
    public static func fileName(for dbid: UInt64) -> String {
        let hex = String(dbid, radix: 16).uppercased()   // Finder writes uppercase names
        return String(repeating: "0", count: max(0, 16 - hex.count)) + hex + ".wav"
    }

    public static func tracksDir(_ mount: URL) -> URL { mount.appendingPathComponent("iPod_Control/Speakable/Tracks") }
    public static func playlistsDir(_ mount: URL) -> URL { mount.appendingPathComponent("iPod_Control/Speakable/Playlists") }

    public static func trackURL(_ mount: URL, dbid: UInt64) -> URL { tracksDir(mount).appendingPathComponent(fileName(for: dbid)) }
    public static func playlistURL(_ mount: URL, dbid: UInt64) -> URL { playlistsDir(mount).appendingPathComponent(fileName(for: dbid)) }
}
