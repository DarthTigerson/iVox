import Foundation

/// Which kind of iPod a volume holds, judged from its database files (read-only).
public enum IPodModel: String, Sendable, Equatable {
    /// iTunesSD ("bdhs") database — what iVox drives today.
    case shuffle4G
    /// iPod nano 6G/7G: SQLite library in `iTunes Library.itlp` plus a signed `iTunesCDB`.
    case nano
    /// An iPod iVox doesn't recognise.
    case unknown

    public var displayName: String {
        switch self {
        case .shuffle4G: "iPod shuffle"
        case .nano: "iPod nano"
        case .unknown: "iPod"
        }
    }
}

/// Any iPod mounted as a disk, supported or not.
public enum IPodVolume {
    /// Volumes that look like an iPod (they have an `iPod_Control` folder). Read-only check.
    public static func detect(in volumes: [URL]) -> [URL] {
        volumes.filter { v in
            var isDir: ObjCBool = false
            return FileManager.default.fileExists(atPath: v.appendingPathComponent("iPod_Control").path, isDirectory: &isDir)
                && isDir.boolValue
        }
    }

    /// The model on `volume`, from the database files it carries.
    public static func model(of volume: URL) -> IPodModel {
        if !ShuffleDriver.detect(in: [volume]).isEmpty { return .shuffle4G }
        let fm = FileManager.default
        let itunes = volume.appendingPathComponent("iPod_Control/iTunes")
        if fm.fileExists(atPath: itunes.appendingPathComponent("iTunes Library.itlp/Library.itdb").path)
            || fm.fileExists(atPath: itunes.appendingPathComponent("iTunesCDB").path) {
            return .nano
        }
        return .unknown
    }
}
