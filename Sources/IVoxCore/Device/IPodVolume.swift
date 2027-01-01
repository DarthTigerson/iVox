import Foundation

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
}
