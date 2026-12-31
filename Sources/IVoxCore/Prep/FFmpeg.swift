import Foundation

public enum PrepError: Error, Equatable, Sendable {
    case toolNotFound(String)
    case toolFailed(tool: String, exitCode: Int32, message: String)
    case sourceFilesMismatch(expected: Int, got: Int)
    case probeFailed(String)
}

/// Thin async wrapper around the ffmpeg / ffprobe command-line tools.
struct FFmpeg: Sendable {
    let ffmpegURL: URL
    var ffprobeURL: URL { ffmpegURL.deletingLastPathComponent().appendingPathComponent("ffprobe") }

    /// Runs ffmpeg with `-nostdin -y -v error` prepended.
    func run(_ args: [String]) async throws {
        _ = try await Self.exec(ffmpegURL, ["-nostdin", "-hide_banner", "-y", "-v", "error"] + args)
    }

    /// Container duration in seconds, via ffprobe.
    func duration(of url: URL) async throws -> Double {
        let out = try await Self.exec(ffprobeURL, ["-v", "error", "-show_entries", "format=duration",
                                                    "-of", "default=noprint_wrappers=1:nokey=1", url.path])
        let s = String(decoding: out, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        guard let d = Double(s) else { throw PrepError.probeFailed("\(url.lastPathComponent): '\(s)'") }
        return d
    }

    /// Escapes a path for an ffmpeg concat-demuxer list (`file '...'`).
    static func concatQuote(_ path: String) -> String {
        "'" + path.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    /// Runs a tool off the cooperative pool; stdout/stderr go to temp files (no pipe deadlocks).
    /// Returns stdout; throws `toolFailed` with the tail of stderr on a nonzero exit.
    static func exec(_ tool: URL, _ args: [String]) async throws -> Data {
        guard FileManager.default.isExecutableFile(atPath: tool.path) else {
            throw PrepError.toolNotFound(tool.path)
        }
        return try await withCheckedThrowingContinuation { cont in
            DispatchQueue.global(qos: .userInitiated).async {
                let fm = FileManager.default
                let base = fm.temporaryDirectory.appendingPathComponent("ivox-exec-\(UUID().uuidString)")
                let outURL = base.appendingPathExtension("out"), errURL = base.appendingPathExtension("err")
                defer { try? fm.removeItem(at: outURL); try? fm.removeItem(at: errURL) }
                do {
                    fm.createFile(atPath: outURL.path, contents: nil)
                    fm.createFile(atPath: errURL.path, contents: nil)
                    let outH = try FileHandle(forWritingTo: outURL), errH = try FileHandle(forWritingTo: errURL)
                    defer { try? outH.close(); try? errH.close() }
                    let p = Process()
                    p.executableURL = tool
                    p.arguments = args
                    p.standardInput = FileHandle.nullDevice
                    p.standardOutput = outH
                    p.standardError = errH
                    try p.run()
                    p.waitUntilExit()
                    let out = (try? Data(contentsOf: outURL)) ?? Data()
                    guard p.terminationStatus == 0 else {
                        let err = String(decoding: (try? Data(contentsOf: errURL)) ?? Data(), as: UTF8.self)
                        cont.resume(throwing: PrepError.toolFailed(tool: tool.lastPathComponent,
                                                                   exitCode: p.terminationStatus,
                                                                   message: String(err.suffix(2000))))
                        return
                    }
                    cont.resume(returning: out)
                } catch {
                    cont.resume(throwing: PrepError.toolFailed(tool: tool.lastPathComponent, exitCode: -1,
                                                               message: "\(error)"))
                }
            }
        }
    }
}
