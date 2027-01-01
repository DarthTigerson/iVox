import Foundation
import Testing
@testable import IVoxCore

// MARK: - URLProtocol mock (routes by unique host so tests can run in parallel)

struct ABSMockResponse: Sendable {
    var status: Int = 200
    var body: Data = Data()
    var headers: [String: String] = ["Content-Type": "application/json"]
}

struct ABSRecordedRequest: Sendable {
    var method: String
    var url: URL
    var headers: [String: String]
    var body: Data?

    var path: String { url.path }
    var jsonBody: [String: Any]? {
        guard let body else { return nil }
        return (try? JSONSerialization.jsonObject(with: body)) as? [String: Any]
    }
}

final class ABSMockURLProtocol: URLProtocol, @unchecked Sendable {
    typealias Handler = @Sendable (ABSRecordedRequest) -> ABSMockResponse

    private static let lock = NSLock()
    nonisolated(unsafe) private static var handlers: [String: Handler] = [:]
    nonisolated(unsafe) private static var recorded: [String: [ABSRecordedRequest]] = [:]

    /// Registers a handler for a fresh host and returns (baseURL, session).
    static func make(_ handler: @escaping Handler) -> (URL, URLSession) {
        let host = "abs-\(UUID().uuidString.lowercased()).test"
        lock.withLock { handlers[host] = handler; recorded[host] = [] }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [ABSMockURLProtocol.self]
        return (URL(string: "https://\(host)")!, URLSession(configuration: config))
    }

    static func requests(for baseURL: URL) -> [ABSRecordedRequest] {
        lock.withLock { recorded[baseURL.host ?? ""] ?? [] }
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let host = request.url?.host ?? ""
        var body = request.httpBody
        if body == nil, let stream = request.httpBodyStream {
            stream.open()
            var data = Data()
            var buf = [UInt8](repeating: 0, count: 4096)
            while stream.hasBytesAvailable {
                let n = stream.read(&buf, maxLength: buf.count)
                if n <= 0 { break }
                data.append(buf, count: n)
            }
            stream.close()
            body = data
        }
        let rec = ABSRecordedRequest(method: request.httpMethod ?? "GET", url: request.url!,
                                     headers: request.allHTTPHeaderFields ?? [:], body: body)
        let handler = Self.lock.withLock { () -> Handler? in
            Self.recorded[host, default: []].append(rec)
            return Self.handlers[host]
        }
        let resp = handler?(rec) ?? ABSMockResponse(status: 500)
        let http = HTTPURLResponse(url: request.url!, statusCode: resp.status, httpVersion: "HTTP/1.1", headerFields: resp.headers)!
        client?.urlProtocol(self, didReceive: http, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: resp.body)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

func absFixture(_ name: String) throws -> Data {
    let url = try #require(Bundle.module.resourceURL?
        .appendingPathComponent("Fixtures").appendingPathComponent("\(name).json"))
    return try Data(contentsOf: url)
}

// MARK: - Tests

@Suite struct ABSClientTests {

    @Test func testLoginReturnsAccessToken() async throws {
        let body = try absFixture("abs-login")
        let (base, session) = ABSMockURLProtocol.make { _ in ABSMockResponse(body: body) }
        let token = try await ABSClient.login(baseURL: base, username: "thomas", password: "pw", session: session)
        #expect(token == "access-jwt-abc")
        let req = try #require(ABSMockURLProtocol.requests(for: base).first)
        #expect(req.method == "POST")
        #expect(req.path == "/login")
        #expect(req.headers["Authorization"] == nil)
        #expect(req.jsonBody?["username"] as? String == "thomas")
        #expect(req.jsonBody?["password"] as? String == "pw")
    }

    @Test func testLoginLegacyTokenFallback() async throws {
        let body = try absFixture("abs-login-legacy")
        let (base, session) = ABSMockURLProtocol.make { _ in ABSMockResponse(body: body) }
        let token = try await ABSClient.login(baseURL: base, username: "u", password: "p", session: session)
        #expect(token == "legacy-token-123")
    }

    @Test func testLoginTokensIncludesRefreshToken() async throws {
        let body = try absFixture("abs-login")
        let (base, session) = ABSMockURLProtocol.make { _ in ABSMockResponse(body: body) }
        let tokens = try await ABSClient.loginTokens(baseURL: base, username: "u", password: "p", session: session)
        #expect(tokens == ABSAuthTokens(accessToken: "access-jwt-abc", refreshToken: "refresh-jwt-xyz"))
        let req = try #require(ABSMockURLProtocol.requests(for: base).first)
        #expect(req.headers["x-return-tokens"] == "true")
    }

    @Test func testRefreshTokens() async throws {
        let body = try absFixture("abs-login")
        let (base, session) = ABSMockURLProtocol.make { _ in ABSMockResponse(body: body) }
        let tokens = try await ABSClient.refreshTokens(baseURL: base, refreshToken: "old-refresh", session: session)
        #expect(tokens.accessToken == "access-jwt-abc")
        let req = try #require(ABSMockURLProtocol.requests(for: base).first)
        #expect(req.method == "POST")
        #expect(req.path == "/auth/refresh")
        #expect(req.headers["x-refresh-token"] == "old-refresh")
    }

    @Test func testLoginBadCredentialsIsUnauthorized() async throws {
        let (base, session) = ABSMockURLProtocol.make { _ in ABSMockResponse(status: 401, body: Data("Unauthorized".utf8)) }
        await #expect(throws: ABSError.unauthorized) {
            _ = try await ABSClient.login(baseURL: base, username: "u", password: "bad", session: session)
        }
    }

    @Test func testLibraries() async throws {
        let body = try absFixture("abs-libraries")
        let (base, session) = ABSMockURLProtocol.make { _ in ABSMockResponse(body: body) }
        let client = ABSClient(baseURL: base, token: "tok", session: session)
        let libs = try await client.libraries()
        #expect(libs == [ABSLibrary(id: "lib-0001", name: "Audiobooks", mediaType: "book"),
                         ABSLibrary(id: "lib-0002", name: "Podcasts", mediaType: "podcast")])
        let req = try #require(ABSMockURLProtocol.requests(for: base).first)
        #expect(req.method == "GET")
        #expect(req.path == "/api/libraries")
        #expect(req.headers["Authorization"] == "Bearer tok")
    }

    @Test func testBaseURLWithSubpath() async throws {
        let body = try absFixture("abs-libraries")
        let (base, session) = ABSMockURLProtocol.make { _ in ABSMockResponse(body: body) }
        let client = ABSClient(baseURL: base.appendingPathComponent("audiobookshelf"), token: "tok", session: session)
        _ = try await client.libraries()
        #expect(ABSMockURLProtocol.requests(for: base).first?.path == "/audiobookshelf/api/libraries")
    }

    @Test func testBooksInLibrary() async throws {
        let body = try absFixture("abs-library-items")
        let (base, session) = ABSMockURLProtocol.make { _ in ABSMockResponse(body: body) }
        let client = ABSClient(baseURL: base, token: "tok", session: session)
        let books = try await client.books(libraryId: "lib-0001")
        #expect(books.count == 2)
        #expect(books[0] == ABSBook(id: "li-0001", title: "Dune", author: "Frank Herbert", duration: 75600.5,
                                    chapters: [], audioFiles: [], sizeBytes: 1012345678,
                                    series: [ABSSeriesRef(name: "Dune", sequence: "1")],
                                    narrators: ["Scott Brick"], addedAt: Date(timeIntervalSince1970: 1_700_000_000),
                                    publishedYear: 1965))
        #expect(books[1].title == "Le Tour du monde en quatre-vingts jours")
        #expect(books[1].author == "Jules Verne")
        let req = try #require(ABSMockURLProtocol.requests(for: base).first)
        #expect(req.method == "GET")
        #expect(req.path == "/api/libraries/lib-0001/items")
        #expect(req.headers["Authorization"] == "Bearer tok")
    }

    @Test func testBookExpanded() async throws {
        let body = try absFixture("abs-item-expanded")
        let (base, session) = ABSMockURLProtocol.make { _ in ABSMockResponse(body: body) }
        let client = ABSClient(baseURL: base, token: "tok", session: session)
        let book = try await client.book(id: "li-0002")
        #expect(book.id == "li-0002")
        #expect(book.author == "Jules Verne")
        #expect(book.duration == 400)
        #expect(book.sizeBytes == 9600000)
        #expect(book.chapters == [ABSChapter(id: 0, start: 0, end: 200, title: "Chapitre 1 — Phileas Fogg"),
                                  ABSChapter(id: 1, start: 200, end: 400, title: "Chapitre 2 — Passepartout")])
        // sorted by index, excluded file dropped
        #expect(book.audioFiles == [
            ABSAudioFile(ino: "1001", index: 1, filename: "01 - Chapitre 1.mp3", duration: 200, codec: "mp3", sizeBytes: 3200000),
            ABSAudioFile(ino: "1002", index: 2, filename: "02 - Chapitre 2.mp3", duration: 200, codec: "mp3", sizeBytes: 3200000),
        ])
        let req = try #require(ABSMockURLProtocol.requests(for: base).first)
        #expect(req.path == "/api/items/li-0002")
        #expect(req.url.query?.contains("expanded=1") == true)
    }

    // MARK: Series (wire format: server/models/Book.js — minified `seriesName` = "Name #seq" joined by ", ",
    // no "#" when the sequence is empty; expanded `series` = [{id, name, sequence}] with sequence nullable)

    @Test func testParseSeriesNameDecimalAndMultiple() {
        #expect(ABSSeriesRef.parse(seriesName: "The Expanse #3, Other #1.5") ==
                [ABSSeriesRef(name: "The Expanse", sequence: "3"), ABSSeriesRef(name: "Other", sequence: "1.5")])
        #expect(ABSSeriesRef.parse(seriesName: "Solo Series") == [ABSSeriesRef(name: "Solo Series", sequence: nil)])
        // "#" inside the name: only the last " #<token>" is the sequence
        #expect(ABSSeriesRef.parse(seriesName: "Book #Club #2") == [ABSSeriesRef(name: "Book #Club", sequence: "2")])
        #expect(ABSSeriesRef.parse(seriesName: "#1 Ladies Detective Agency #4") ==
                [ABSSeriesRef(name: "#1 Ladies Detective Agency", sequence: "4")])
        #expect(ABSSeriesRef.parse(seriesName: "A, B #2") ==
                [ABSSeriesRef(name: "A", sequence: nil), ABSSeriesRef(name: "B", sequence: "2")])
        #expect(ABSSeriesRef.parse(seriesName: "") == [])
        #expect(ABSSeriesRef.parse(seriesName: "  ") == [])
    }

    @Test func testBooksListDecodesSeries() async throws {
        let body = Data("""
        {"results":[
          {"id":"li-1","mediaType":"book","media":{"metadata":{"title":"Leviathan Wakes","authorName":"James S. A. Corey",
             "seriesName":"The Expanse #1, Expanse Universe #1.5"},"duration":10}},
          {"id":"li-2","mediaType":"book","media":{"metadata":{"title":"Solo","authorName":"X","seriesName":""},"duration":1}},
          {"id":"li-3","mediaType":"book","media":{"metadata":{"title":"No key","authorName":"Y"},"duration":1}}
        ],"total":3}
        """.utf8)
        let (base, session) = ABSMockURLProtocol.make { _ in ABSMockResponse(body: body) }
        let books = try await ABSClient(baseURL: base, token: "t", session: session).books(libraryId: "lib")
        #expect(books[0].series == [ABSSeriesRef(name: "The Expanse", sequence: "1"),
                                    ABSSeriesRef(name: "Expanse Universe", sequence: "1.5")])
        #expect(books[1].series == [])
        #expect(books[2].series == [])
    }

    @Test func testBookExpandedDecodesSeries() async throws {
        let body = Data("""
        {"id":"li-9","mediaType":"book","media":{"metadata":{"title":"Caliban's War","authorName":"James S. A. Corey",
          "series":[{"id":"se-1","name":"The Expanse","sequence":"2"},{"id":"se-2","name":"Loose","sequence":null}],
          "seriesName":"The Expanse #2, Loose"},
          "duration":10,"chapters":[],"audioFiles":[]}}
        """.utf8)
        let (base, session) = ABSMockURLProtocol.make { _ in ABSMockResponse(body: body) }
        let book = try await ABSClient(baseURL: base, token: "t", session: session).book(id: "li-9")
        #expect(book.series == [ABSSeriesRef(name: "The Expanse", sequence: "2"), ABSSeriesRef(name: "Loose", sequence: nil)])
    }

    @Test func testBookCodableWithoutSeriesKey() throws {
        let json = Data(#"{"id":"a","title":"T","author":"A","duration":1,"chapters":[],"audioFiles":[],"sizeBytes":2}"#.utf8)
        let book = try JSONDecoder().decode(ABSBook.self, from: json)
        #expect(book.series == [])
        let withSeries = ABSBook(id: "a", title: "T", author: "A", duration: 1, chapters: [], audioFiles: [], sizeBytes: 2,
                                 series: [ABSSeriesRef(name: "S", sequence: "1")])
        #expect(try JSONDecoder().decode(ABSBook.self, from: JSONEncoder().encode(withSeries)) == withSeries)
    }

    @Test func testDownloadAudioFile() async throws {
        let payload = Data((0..<10_000).map { UInt8($0 % 251) })
        let (base, session) = ABSMockURLProtocol.make { _ in
            ABSMockResponse(body: payload, headers: ["Content-Type": "audio/mpeg"])
        }
        let client = ABSClient(baseURL: base, token: "tok", session: session)
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("ivox-dl-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let dest = dir.appendingPathComponent("sub/01.mp3")
        try await client.downloadAudioFile(itemId: "li-0002", ino: "1001", to: dest)
        #expect(try Data(contentsOf: dest) == payload)
        // overwriting an existing file works
        try await client.downloadAudioFile(itemId: "li-0002", ino: "1001", to: dest)
        #expect(try Data(contentsOf: dest) == payload)
        let req = try #require(ABSMockURLProtocol.requests(for: base).first)
        #expect(req.method == "GET")
        #expect(req.path == "/api/items/li-0002/file/1001/download")
        #expect(req.headers["Authorization"] == "Bearer tok")
    }

    @Test func testDownloadErrorDoesNotCreateFile() async throws {
        let (base, session) = ABSMockURLProtocol.make { _ in ABSMockResponse(status: 403, body: Data("Forbidden".utf8)) }
        let client = ABSClient(baseURL: base, token: "tok", session: session)
        let dest = FileManager.default.temporaryDirectory.appendingPathComponent("ivox-dl-\(UUID().uuidString).mp3")
        await #expect(throws: ABSError.http(403)) {
            try await client.downloadAudioFile(itemId: "x", ino: "1", to: dest)
        }
        #expect(!FileManager.default.fileExists(atPath: dest.path))
    }

    @Test func testProgress() async throws {
        let body = try absFixture("abs-progress")
        let (base, session) = ABSMockURLProtocol.make { _ in ABSMockResponse(body: body) }
        let client = ABSClient(baseURL: base, token: "tok", session: session)
        let p = try await client.progress(itemId: "li-0001")
        #expect(p == ABSProgress(libraryItemId: "li-0001", currentTime: 18900.125, duration: 75600.5,
                                 progress: 0.25, isFinished: false, lastUpdate: 1767200000000))
        let req = try #require(ABSMockURLProtocol.requests(for: base).first)
        #expect(req.method == "GET")
        #expect(req.path == "/api/me/progress/li-0001")
    }

    @Test func testProgressNotFoundIsNil() async throws {
        let (base, session) = ABSMockURLProtocol.make { _ in ABSMockResponse(status: 404, body: Data("Not Found".utf8)) }
        let client = ABSClient(baseURL: base, token: "tok", session: session)
        #expect(try await client.progress(itemId: "nope") == nil)
    }

    @Test func testUnauthorizedMapsToError() async throws {
        let (base, session) = ABSMockURLProtocol.make { _ in ABSMockResponse(status: 401) }
        let client = ABSClient(baseURL: base, token: "expired", session: session)
        await #expect(throws: ABSError.unauthorized) { _ = try await client.libraries() }
    }

    @Test func testServerErrorMapsToHTTP() async throws {
        let (base, session) = ABSMockURLProtocol.make { _ in ABSMockResponse(status: 500) }
        let client = ABSClient(baseURL: base, token: "tok", session: session)
        await #expect(throws: ABSError.http(500)) { _ = try await client.libraries() }
    }

    @Test func testBadJSONIsDecodingError() async throws {
        let (base, session) = ABSMockURLProtocol.make { _ in ABSMockResponse(body: Data("{\"nope\":1}".utf8)) }
        let client = ABSClient(baseURL: base, token: "tok", session: session)
        do {
            _ = try await client.libraries()
            Issue.record("expected decoding error")
        } catch let ABSError.decoding(msg) {
            #expect(!msg.isEmpty)
        }
    }

    @Test func testUpdateProgress() async throws {
        let (base, session) = ABSMockURLProtocol.make { _ in ABSMockResponse(status: 200, body: Data("OK".utf8)) }
        let client = ABSClient(baseURL: base, token: "tok", session: session)
        try await client.updateProgress(ABSProgress(libraryItemId: "li-0001", currentTime: 1234.5, duration: 75600.5,
                                                    progress: 0.0163, isFinished: false, lastUpdate: 0))
        let req = try #require(ABSMockURLProtocol.requests(for: base).first)
        #expect(req.method == "PATCH")
        #expect(req.path == "/api/me/progress/li-0001")
        #expect(req.headers["Authorization"] == "Bearer tok")
        #expect(req.headers["Content-Type"]?.hasPrefix("application/json") == true)
        let json = try #require(req.jsonBody)
        #expect(Set(json.keys) == ["currentTime", "duration", "progress", "isFinished"])
        #expect(json["currentTime"] as? Double == 1234.5)
        #expect(json["duration"] as? Double == 75600.5)
        #expect(json["progress"] as? Double == 0.0163)
        #expect(json["isFinished"] as? Bool == false)
    }

    @Test func testSyncLocalSession() async throws {
        let (base, session) = ABSMockURLProtocol.make { _ in ABSMockResponse(status: 200, body: Data("OK".utf8)) }
        let client = ABSClient(baseURL: base, token: "tok", session: session)
        // 2026-12-31 18:00:00 UTC (a Thursday)
        let date = Date(timeIntervalSince1970: 1_798_740_000)
        let s = ListeningSession(id: "5f0c7c4e-1111-4222-8333-444455556666", libraryItemId: "li-0001",
                                 displayTitle: "Dune", displayAuthor: "Frank Herbert", duration: 75600.5,
                                 startTime: 100, currentTime: 700, timeListening: 600, date: date)
        try await client.syncLocalSession(s, deviceName: "iPod shuffle")
        let req = try #require(ABSMockURLProtocol.requests(for: base).first)
        #expect(req.method == "POST")
        #expect(req.path == "/api/session/local")
        #expect(req.headers["Authorization"] == "Bearer tok")
        let json = try #require(req.jsonBody)
        for key in ["id", "libraryItemId", "mediaType", "displayTitle", "displayAuthor", "duration", "timeListening",
                    "startTime", "currentTime", "startedAt", "updatedAt", "date", "dayOfWeek", "deviceInfo"] {
            #expect(json[key] != nil, "missing \(key)")
        }
        #expect(json["id"] as? String == "5f0c7c4e-1111-4222-8333-444455556666")
        #expect(json["mediaType"] as? String == "book")
        #expect(json["timeListening"] as? Double == 600)
        #expect(json["startTime"] as? Double == 100)
        #expect(json["currentTime"] as? Double == 700)
        #expect(json["updatedAt"] as? Int64 == 1_798_740_000_000)
        let startedAt: Int64 = 1_798_739_400_000
        #expect(json["startedAt"] as? Int64 == startedAt)
        #expect(json["playMethod"] as? Int == 3)
        let info = try #require(json["deviceInfo"] as? [String: Any])
        #expect(info["clientName"] as? String == "iVox")
        #expect(info["deviceName"] as? String == "iPod shuffle")
        // date/dayOfWeek use the local calendar; check against the same formatter
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
        #expect(json["date"] as? String == f.string(from: date))
        f.dateFormat = "EEEE"
        #expect(json["dayOfWeek"] as? String == f.string(from: date))
    }

    @Test func testSessionDateFieldsInFixedTimeZone() throws {
        let date = Date(timeIntervalSince1970: 1_798_740_000) // 2026-12-31T18:00:00Z
        let utc = ABSClient.sessionDateFields(date, timeZone: TimeZone(identifier: "UTC")!)
        #expect(utc.date == "2026-12-31")
        #expect(utc.dayOfWeek == "Thursday")
        let tokyo = ABSClient.sessionDateFields(date, timeZone: TimeZone(identifier: "Asia/Tokyo")!)
        #expect(tokyo.date == "2027-01-01")
        #expect(tokyo.dayOfWeek == "Friday")
    }

    @Test func testCoverSendsAuthAndWidth() async throws {
        let png = Data([0x89, 0x50, 0x4E, 0x47])
        let (base, session) = ABSMockURLProtocol.make { _ in ABSMockResponse(body: png, headers: ["Content-Type": "image/png"]) }
        let client = ABSClient(baseURL: base, token: "tok", session: session)
        #expect(try await client.cover(itemId: "li-0001", width: 400) == png)
        let req = try #require(ABSMockURLProtocol.requests(for: base).first)
        #expect(req.method == "GET")
        #expect(req.path == "/api/items/li-0001/cover")
        #expect(req.url.query == "width=400")
        #expect(req.headers["Authorization"] == "Bearer tok")
    }

    @Test func testCoverMissingIs404() async throws {
        let (base, session) = ABSMockURLProtocol.make { _ in ABSMockResponse(status: 404) }
        let client = ABSClient(baseURL: base, token: "tok", session: session)
        await #expect(throws: ABSError.http(404)) { _ = try await client.cover(itemId: "x") }
    }

    @Test func testMediaProgressFromMe() async throws {
        let body = Data("""
        {"id":"u1","username":"thomas","mediaProgress":[
          {"id":"p1","libraryItemId":"li-1","episodeId":null,"duration":100,"progress":0.5,"currentTime":50,"isFinished":false,"lastUpdate":1767200000000},
          {"id":"p2","libraryItemId":"pod-1","episodeId":"ep-1","duration":10,"progress":1,"currentTime":10,"isFinished":true,"lastUpdate":1},
          {"id":"p3","libraryItemId":"li-2","duration":200,"progress":1,"currentTime":200,"isFinished":true,"lastUpdate":5}
        ]}
        """.utf8)
        let (base, session) = ABSMockURLProtocol.make { _ in ABSMockResponse(body: body) }
        let client = ABSClient(baseURL: base, token: "tok", session: session)
        let all = try await client.mediaProgress()
        #expect(all == [
            ABSProgress(libraryItemId: "li-1", currentTime: 50, duration: 100, progress: 0.5, isFinished: false, lastUpdate: 1767200000000),
            ABSProgress(libraryItemId: "li-2", currentTime: 200, duration: 200, progress: 1, isFinished: true, lastUpdate: 5),
        ])
        #expect(ABSMockURLProtocol.requests(for: base).first?.path == "/api/me")
    }
}
