import Foundation
import Testing
@testable import IVoxCore

@Test func testStatsRoundTrip() throws {
    let entries = [
        ShuffleStatEntry(bookmarkMs: 33_292, playCount: 0, skipCount: 0, lastPlayed: 0),
        ShuffleStatEntry(bookmarkMs: 1, playCount: 3, skipCount: 2, lastPlayed: 0xDEAD_BEEF, lastSkipped: 77),
    ]
    let data = ITunesStats.encode(entries)
    #expect(data.count == 8 + 2 * 0x20)
    #expect(try ITunesStats.decode(data) == entries)
}

@Test func testStatsDecodeEmptyOrMissing() throws {
    #expect(try ITunesStats.decode(Data()) == [])
    let missing = FileManager.default.temporaryDirectory.appendingPathComponent("no-such-\(UUID())/iTunesStats")
    #expect(try ITunesStats.read(from: missing) == [])
}

@Test func testStatsDecodeRejectsTruncated() {
    var data = ITunesStats.encode([ShuffleStatEntry(bookmarkMs: 1, playCount: 1, skipCount: 1, lastPlayed: 1)])
    data.removeLast(5)
    #expect(throws: DeviceError.self) { try ITunesStats.decode(data) }
}

@Test func testStatsDecodeRealDevice() throws {
    let entries = try ITunesStats.decode(try Fixture.data("iTunesStats"))
    #expect(entries == [ShuffleStatEntry(bookmarkMs: 33_292, playCount: 0, skipCount: 0, lastPlayed: 0)])
}

@Test func testStatsReencodeRealIsIdentical() throws {
    let original = try Fixture.data("iTunesStats")
    #expect(ITunesStats.encode(try ITunesStats.decode(original)) == original)
}
