import Foundation

/// Bounds-checked little-endian reader. Every out-of-range read throws `corruptDatabase`.
struct LEReader {
    let data: Data
    let what: String

    init(_ data: Data, what: String) {
        // Re-base so indices start at 0 regardless of the slice we were given.
        self.data = Data(data)
        self.what = what
    }

    var count: Int { data.count }

    func check(_ offset: Int, _ length: Int) throws {
        guard offset >= 0, length >= 0, offset + length <= data.count else {
            throw DeviceError.corruptDatabase("\(what): read of \(length) bytes at \(offset) past end (\(data.count))")
        }
    }

    func u8(_ o: Int) throws -> UInt8 { try check(o, 1); return data[o] }

    func u16(_ o: Int) throws -> UInt16 {
        try check(o, 2)
        return UInt16(data[o]) | UInt16(data[o + 1]) << 8
    }

    func u32(_ o: Int) throws -> UInt32 {
        try check(o, 4)
        var v: UInt32 = 0
        for i in 0..<4 { v |= UInt32(data[o + i]) << (8 * UInt32(i)) }
        return v
    }

    func u64(_ o: Int) throws -> UInt64 {
        try check(o, 8)
        var v: UInt64 = 0
        for i in 0..<8 { v |= UInt64(data[o + i]) << (8 * UInt64(i)) }
        return v
    }

    func bytes(_ o: Int, _ n: Int) throws -> Data { try check(o, n); return data.subdata(in: o..<(o + n)) }

    func tag(_ o: Int) throws -> String { String(decoding: try bytes(o, 4), as: UTF8.self) }
}

/// Little-endian writer with back-patching.
struct LEWriter {
    private(set) var data = Data()

    var position: Int { data.count }

    mutating func u8(_ v: UInt8) { data.append(v) }
    mutating func u16(_ v: UInt16) { withUnsafeBytes(of: v.littleEndian) { data.append(contentsOf: $0) } }
    mutating func u32(_ v: UInt32) { withUnsafeBytes(of: v.littleEndian) { data.append(contentsOf: $0) } }
    mutating func u64(_ v: UInt64) { withUnsafeBytes(of: v.littleEndian) { data.append(contentsOf: $0) } }
    mutating func bytes(_ d: Data) { data.append(d) }
    mutating func zeros(_ n: Int) { data.append(Data(count: n)) }
    mutating func tag(_ s: String) { data.append(contentsOf: Array(s.utf8)) }

    mutating func patch32(_ v: UInt32, at o: Int) {
        withUnsafeBytes(of: v.littleEndian) { raw in
            for i in 0..<4 { data[o + i] = raw[i] }
        }
    }
}

/// Returns `d` if it has exactly `n` bytes, else zero-padded / truncated to `n`.
func fixedLength(_ d: Data, _ n: Int) -> Data {
    if d.count == n { return d }
    if d.count > n { return d.prefix(n) }
    return d + Data(count: n - d.count)
}
