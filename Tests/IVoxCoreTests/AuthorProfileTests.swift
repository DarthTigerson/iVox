import Foundation
import Testing
@testable import IVoxCore

@Suite struct AuthorProfileTests {

    private func book(_ id: String, author: String = "A", narrators: [String] = [], series: String? = nil,
                      duration: Double = 3600) -> ABSBook {
        ABSBook(id: id, title: id, author: author, duration: duration, chapters: [], audioFiles: [], sizeBytes: 0,
                series: series.map { [ABSSeriesRef(name: $0, sequence: nil)] } ?? [], narrators: narrators)
    }

    // MARK: ABS

    @Test func testAuthorsDecodeLeniently() async throws {
        let json = Data(#"""
        {"authors":[
          {"id":"au-1","asin":null,"name":"Ursula K. Le Guin","description":"Wrote Earthsea.","imagePath":"/metadata/authors/au-1.jpg",
           "addedAt":1,"updatedAt":2,"numBooks":4,"libraryId":"lib-1"},
          {"id":"au-2","name":"Nobody","description":null,"imagePath":null},
          {"id":"au-3","name":"Empty Bio","description":"  "}
        ]}
        """#.utf8)
        let (base, session) = ABSMockURLProtocol.make { _ in ABSMockResponse(body: json) }
        let authors = try await ABSClient(baseURL: base, token: "t", session: session).authors(libraryId: "lib-1")
        #expect(authors == [
            ABSAuthor(id: "au-1", name: "Ursula K. Le Guin", description: "Wrote Earthsea.",
                      imagePath: "/metadata/authors/au-1.jpg", numBooks: 4),
            ABSAuthor(id: "au-2", name: "Nobody", description: nil, imagePath: nil, numBooks: nil),
            ABSAuthor(id: "au-3", name: "Empty Bio", description: nil, imagePath: nil, numBooks: nil),
        ])
        let req = try #require(ABSMockURLProtocol.requests(for: base).first)
        #expect(req.path == "/api/libraries/lib-1/authors")
        #expect(req.headers["Authorization"] == "Bearer t")
    }

    @Test func testAuthorsAcceptResultsKey() async throws {
        let json = Data(#"{"results":[{"id":"au-9","name":"Nine","numBooks":"x"}],"total":1}"#.utf8)
        let (base, session) = ABSMockURLProtocol.make { _ in ABSMockResponse(body: json) }
        let authors = try await ABSClient(baseURL: base, token: "t", session: session).authors(libraryId: "l")
        #expect(authors == [ABSAuthor(id: "au-9", name: "Nine", description: nil, imagePath: nil, numBooks: nil)])
    }

    @Test func testAuthorsSkipEntriesWithoutIdOrName() async throws {
        let json = Data(#"{"authors":[{"id":"au-1"},{"name":"No id"},{"id":"au-2","name":"Ok"}]}"#.utf8)
        let (base, session) = ABSMockURLProtocol.make { _ in ABSMockResponse(body: json) }
        let authors = try await ABSClient(baseURL: base, token: "t", session: session).authors(libraryId: "l")
        #expect(authors.map(\.id) == ["au-2"])
    }

    @Test func testAuthorById() async throws {
        let json = Data(#"{"id":"au-1","name":"Le Guin","description":"Fresh bio","imagePath":null}"#.utf8)
        let (base, session) = ABSMockURLProtocol.make { _ in ABSMockResponse(body: json) }
        let a = try await ABSClient(baseURL: base, token: "t", session: session).author(id: "au-1")
        #expect(a == ABSAuthor(id: "au-1", name: "Le Guin", description: "Fresh bio", imagePath: nil, numBooks: nil))
        #expect(ABSMockURLProtocol.requests(for: base).first?.path == "/api/authors/au-1")
    }

    @Test func testAuthorImageSendsWidth() async throws {
        let jpg = Data([0xFF, 0xD8, 0xFF])
        let (base, session) = ABSMockURLProtocol.make { _ in ABSMockResponse(body: jpg, headers: ["Content-Type": "image/jpeg"]) }
        let data = try await ABSClient(baseURL: base, token: "tok", session: session).authorImage(authorId: "au-1", width: 256)
        #expect(data == jpg)
        let req = try #require(ABSMockURLProtocol.requests(for: base).first)
        #expect(req.path == "/api/authors/au-1/image")
        #expect(req.url.query == "width=256")
        #expect(req.headers["Authorization"] == "Bearer tok")
    }

    @Test func testAuthorImageMissingIsNil() async throws {
        let (base, session) = ABSMockURLProtocol.make { _ in ABSMockResponse(status: 404) }
        let data = try await ABSClient(baseURL: base, token: "t", session: session).authorImage(authorId: "au-1")
        #expect(data == nil)
    }

    @Test func testAuthorImageOtherErrorsThrow() async throws {
        let (base, session) = ABSMockURLProtocol.make { _ in ABSMockResponse(status: 500) }
        await #expect(throws: ABSError.http(500)) {
            _ = try await ABSClient(baseURL: base, token: "t", session: session).authorImage(authorId: "au-1")
        }
    }

    // MARK: Matching and stats

    @Test func testMatchAuthorByNameCaseInsensitively() {
        let authors = [ABSAuthor(id: "1", name: "Mira Calder", description: nil, imagePath: nil, numBooks: nil),
                       ABSAuthor(id: "2", name: "Theo Larkin", description: "Bio", imagePath: nil, numBooks: nil)]
        #expect(Browse.author(named: "theo larkin", in: authors)?.id == "2")
        #expect(Browse.author(named: " Mira Calder ", in: authors)?.id == "1")
        #expect(Browse.author(named: "Someone", in: authors) == nil)
    }

    @Test func testProfileStats() {
        let books = [book("a", series: "S1", duration: 3600), book("b", series: "S1", duration: 1800),
                     book("c", series: "S2", duration: 600), book("d", duration: 0)]
        let progress = ["a": ABSProgress(libraryItemId: "a", currentTime: 3600, duration: 3600, progress: 1, isFinished: true, lastUpdate: 1),
                        "b": ABSProgress(libraryItemId: "b", currentTime: 10, duration: 1800, progress: 0.1, isFinished: false, lastUpdate: 1)]
        let s = Browse.profileStats(books, progress: progress, onDevice: ["c", "zzz"])
        #expect(s == ProfileStats(books: 4, series: ["S1", "S2"], duration: 6000, finished: 1, onDevice: 1))
    }

    @Test func testCoNamesForNarratorAndAuthor() {
        let books = [book("a", author: "Zed, Amy", narrators: ["Nia"]), book("b", author: "amy", narrators: ["Nia"]),
                     book("c", author: "Bob", narrators: ["Nia", "Oli"])]
        // Authors a narrator has read, most books first then by name, case-insensitively merged.
        #expect(Browse.authors(narratedBy: "nia", in: books) == ["Amy", "Bob", "Zed"])
        #expect(Browse.authors(narratedBy: "Oli", in: books) == ["Bob"])
        #expect(Browse.authors(narratedBy: "Nobody", in: books) == [])
    }
}
