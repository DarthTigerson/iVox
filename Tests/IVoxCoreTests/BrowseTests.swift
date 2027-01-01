import Foundation
import Testing
@testable import IVoxCore

@Suite struct BrowseTests {

    @Test func testBooksListDecodesBrowseMetadata() async throws {
        let body = try absFixture("abs-library-items")
        let (base, session) = ABSMockURLProtocol.make { _ in ABSMockResponse(body: body) }
        let books = try await ABSClient(baseURL: base, token: "t", session: session).books(libraryId: "lib-0001")
        #expect(books[0].narrators == ["Scott Brick"])
        #expect(books[0].publishedYear == 1965)
        #expect(books[0].addedAt == Date(timeIntervalSince1970: 1_700_000_000))
        #expect(books[1].narrators == [])
    }

    @Test func testNarratorNameSplitsAndExpandedListWins() throws {
        let minified = Data(#"{"id":"a","media":{"metadata":{"title":"T","narratorName":"Ray Porter, Jefferson Mays","publishedYear":"n/a"}}}"#.utf8)
        let a = try JSONDecoder().decode(LibraryItemDTO.self, from: minified).toBook()
        #expect(a.narrators == ["Ray Porter", "Jefferson Mays"])
        #expect(a.publishedYear == nil)
        let expanded = Data(#"{"id":"b","media":{"metadata":{"title":"T","narrators":["Kate Reading"],"narratorName":"ignored"}}}"#.utf8)
        #expect(try JSONDecoder().decode(LibraryItemDTO.self, from: expanded).toBook().narrators == ["Kate Reading"])
    }

    @Test func testBookCodableRoundTripsBrowseFields() throws {
        var b = shelfBook("a", "T")
        b.narrators = ["N"]; b.publishedYear = 2001; b.addedAt = Date(timeIntervalSince1970: 5)
        #expect(try JSONDecoder().decode(ABSBook.self, from: JSONEncoder().encode(b)) == b)
        // old cache JSON without the keys still decodes
        let old = Data(#"{"id":"a","title":"T","author":"A","duration":1,"chapters":[],"audioFiles":[],"sizeBytes":2}"#.utf8)
        let d = try JSONDecoder().decode(ABSBook.self, from: old)
        #expect(d.narrators == [] && d.publishedYear == nil && d.addedAt == nil)
    }

    @Test func testAuthorNamesSplit() {
        var b = shelfBook("a", "T")
        b.author = "James S. A. Corey, Ty Franck"
        #expect(b.authorNames == ["James S. A. Corey", "Ty Franck"])
        b.author = ""
        #expect(b.authorNames == [])
    }

    @Test func testCollections() async throws {
        let json = Data(#"""
        {"results":[{"id":"col-1","name":"Favourites","books":[{"id":"li-2"},{"id":"li-1"}]},
                    {"id":"col-2","name":"Empty"}],"total":2}
        """#.utf8)
        let (base, session) = ABSMockURLProtocol.make { _ in ABSMockResponse(body: json) }
        let cols = try await ABSClient(baseURL: base, token: "t", session: session).collections(libraryId: "lib-1")
        #expect(cols == [ABSCollection(id: "col-1", name: "Favourites", bookIds: ["li-2", "li-1"]),
                         ABSCollection(id: "col-2", name: "Empty", bookIds: [])])
        #expect(ABSMockURLProtocol.requests(for: base).first?.path == "/api/libraries/lib-1/collections")
    }

    @Test func testGroupByAuthorAndNarrator() {
        var a = shelfBook("a", "A1"); a.author = "Zed, Amy"; a.narrators = ["Nia"]
        var b = shelfBook("b", "B1"); b.author = "amy"; b.narrators = []
        var c = shelfBook("c", "C1"); c.author = "Bob"; c.narrators = ["Nia", "Oli"]
        let authors = Browse.groups([a, b, c], by: .author)
        #expect(authors.map(\.name) == ["Amy", "Bob", "Zed"])       // case-insensitive merge, sorted
        #expect(authors[0].books.map(\.id) == ["a", "b"])
        let narrators = Browse.groups([a, b, c], by: .narrator)
        #expect(narrators.map(\.name) == ["Nia", "Oli"])
        #expect(narrators[0].books.map(\.id) == ["a", "c"])
    }

    @Test func testCollectionBooksKeepCollectionOrderAndSkipUnknown() {
        let books = [shelfBook("li-1", "One"), shelfBook("li-2", "Two")]
        let col = ABSCollection(id: "c", name: "C", bookIds: ["li-2", "gone", "li-1"])
        #expect(Browse.books(in: col, from: books).map(\.id) == ["li-2", "li-1"])
    }

    @Test func testSortKeys() {
        var a = shelfBook("a", "Beta", duration: 10); a.addedAt = Date(timeIntervalSince1970: 1); a.publishedYear = 2000
        var b = shelfBook("b", "alpha", duration: 30); b.addedAt = Date(timeIntervalSince1970: 3); b.publishedYear = nil
        var c = shelfBook("c", "Gamma", duration: 20); c.addedAt = nil; c.publishedYear = 1990
        let p = ["c": shelfProgress("c", 0.5, lastUpdate: 9), "a": shelfProgress("a", 0.5, lastUpdate: 2)]
        #expect(Browse.sorted([a, b, c], by: .title, progress: p).map(\.id) == ["b", "a", "c"])
        #expect(Browse.sorted([a, b, c], by: .recentlyAdded, progress: p).map(\.id) == ["b", "a", "c"])
        #expect(Browse.sorted([a, b, c], by: .recentlyListened, progress: p).map(\.id) == ["c", "a", "b"])
        #expect(Browse.sorted([a, b, c], by: .length, progress: p).map(\.id) == ["a", "c", "b"])
        #expect(Browse.sorted([a, b, c], by: .published, progress: p).map(\.id) == ["c", "a", "b"]) // unknown last
        #expect(Browse.sorted([c, a, b], by: .library, progress: p).map(\.id) == ["c", "a", "b"])
    }
}
