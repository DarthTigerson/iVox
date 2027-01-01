import Foundation
import Testing
@testable import IVoxCore

enum Fixture {
    static func url(_ name: String) -> URL {
        Bundle.module.resourceURL!.appendingPathComponent("Fixtures/shuffle4g-real/\(name)")
    }
    static func data(_ name: String) throws -> Data { try Data(contentsOf: url(name)) }
}

private func sampleDB() -> ShuffleDatabase {
    let book = ShuffleTrackRecord(path: "/iPod_Control/Music/F00/IVOX0001.m4a", durationMs: 61_000,
                                  trackNumber: 1, isAudiobook: true, dontSkipOnShuffle: false,
                                  rememberPosition: true, dbid: 0x1122_3344_5566_7788)
    var book2 = book
    book2.path = "/iPod_Control/Music/F01/IVOX0002.mp3"; book2.trackNumber = 2
    book2.dbid = 0xAABB_CCDD_EEFF_0011; book2.fileType = .mp3; book2.bookmarkMs = 1234
    let song = ShuffleTrackRecord(path: "/iPod_Control/Music/F02/SONG.mp3", durationMs: 200_000,
                                  trackNumber: 7, isAudiobook: false, dontSkipOnShuffle: true,
                                  rememberPosition: false, dbid: 42, fileType: .mp3)
    return ShuffleDatabase(
        tracks: [book, book2, song],
        playlists: [
            ShufflePlaylist(name: "", kind: .master, trackIndices: [2]),
            ShufflePlaylist(name: "", kind: .audiobook, trackIndices: [0, 1], dbid: 0xDEAD_BEEF),
        ])
}

@Test func testEncodeHeaderMagic() throws {
    let data = try ITunesSD.encode(sampleDB())
    #expect(data.prefix(4) == Data("bdhs".utf8))
    #expect(data.count > 0x40)
}

@Test func testRoundTrip() throws {
    let db = sampleDB()
    let decoded = try ITunesSD.decode(try ITunesSD.encode(db))
    #expect(decoded == db)
}

@Test func testRoundTripUnicodeTitles() throws {
    // iTunesSD stores no titles (they live in iTunesDB / iVox's sidecar), but it stores the
    // UTF-8 path; make sure non-ASCII survives there. Title round-trip is covered in ShuffleDriverTests.
    var db = sampleDB()
    db.tracks[0].path = "/iPod_Control/Music/F00/Café Über 日本語.m4a"
    let decoded = try ITunesSD.decode(try ITunesSD.encode(db))
    #expect(decoded.tracks[0].path == "/iPod_Control/Music/F00/Café Über 日本語.m4a")
}

@Test func testEncodeRejectsTooLongPath() {
    var db = sampleDB()
    db.tracks[0].path = "/" + String(repeating: "a", count: 300)
    #expect(throws: DeviceError.self) { try ITunesSD.encode(db) }
}

@Test func testDecodeRejectsGarbage() {
    #expect(throws: DeviceError.corruptDatabase("not an iTunesSD (bad magic)")) {
        try ITunesSD.decode(Data("hello world, this is not an iPod database at all.....".utf8) + Data(count: 64))
    }
    #expect(throws: DeviceError.self) { try ITunesSD.decode(Data([0x62, 0x64])) }
    // Valid magic but truncated body.
    var truncated = try! ITunesSD.encode(sampleDB())
    truncated.removeLast(100)
    #expect(throws: DeviceError.self) { try ITunesSD.decode(truncated) }
}

@Test func testDecodeRealDevice() throws {
    let db = try ITunesSD.decode(try Fixture.data("iTunesSD"))
    #expect(db.header.version == 0x0201_0001)
    #expect(db.header.voiceOverEnabled == false)
    #expect(db.tracks.count == 1)
    let t = db.tracks[0]
    #expect(t.path == "/iPod_Control/Music/F01/YWPV.m4b")
    #expect(t.fileType == .aac)
    #expect(t.durationMs == 0x02A9_0084)
    #expect(t.rememberPosition == true)
    #expect(t.dontSkipOnShuffle == false)
    #expect(t.isAudiobook == true)
    #expect(t.dbid == 5_161_246_385_283_064_582)   // == AudiobookTrackIDs in iTunesPrefs.plist
    #expect(t.albumId == 0x30B6)
    #expect(t.artistId == 0x30B4)
    #expect(t.chapterStartsMs.count == 27)
    #expect(t.chapterStartsMs.first == 0)
    #expect(t.chapterStartsMs.last == 0x02A7_F482)
    #expect(db.playlists.count == 1)
    #expect(db.playlists[0].kind == .audiobook)
    #expect(db.playlists[0].trackIndices == [0])
    #expect(db.playlists[0].dbid == 0xCE60_153A_037E_08F2)
}

@Test func testReencodeRealIsIdentical() throws {
    let original = try Fixture.data("iTunesSD")
    let reencoded = try ITunesSD.encode(try ITunesSD.decode(original))
    #expect(reencoded == original)
}

/// What Finder writes after removing the last track: bdhs (version 0x02010001) with track count 0, hths offset 0
/// (no track list at all) and an empty 0x44-byte hphs. Must decode as an empty database, not "missing hths at 0".
@Test func testDecodesFinderEmptyDatabase() throws {
    var d = Data(count: 0x40 + 0x44)
    func put32(_ o: Int, _ v: UInt32) { withUnsafeBytes(of: v.littleEndian) { d.replaceSubrange(o..<o + 4, with: $0) } }
    d.replaceSubrange(0..<4, with: Array("bdhs".utf8))
    put32(0x04, 0x0201_0001); put32(0x08, 0x40)
    d[0x1D] = 1                                   // VoiceOver on
    put32(0x28, 0x40)                             // hphs offset; hths offset (0x24) stays 0
    d.replaceSubrange(0x40..<0x44, with: Array("hphs".utf8))
    put32(0x44, 0x44)
    for k in stride(from: 0x4C, to: 0x6C, by: 8) { put32(k, 0xFFFF_FFFF) }
    let db = try ITunesSD.decode(d)
    #expect(db.tracks.isEmpty && db.playlists.isEmpty)
    #expect(db.header.voiceOverEnabled)
}
