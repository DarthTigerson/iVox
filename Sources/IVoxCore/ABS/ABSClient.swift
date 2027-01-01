import Foundation

public enum ABSError: Error, Equatable, Sendable {
    case unauthorized
    case http(Int)
    case decoding(String)
}

/// Minimal Audiobookshelf REST client. See ABSDTOs.swift for the wire formats and their sources.
public final class ABSClient: Sendable {
    public let baseURL: URL
    public let token: String?
    private let session: URLSession

    /// Name iVox reports to ABS as the client (shows in ABS listening sessions).
    public static let clientName = "iVox"
    public static let clientVersion = "0.1"

    public init(baseURL: URL, token: String?, session: URLSession = .shared) {
        self.baseURL = baseURL; self.token = token; self.session = session
    }

    // MARK: Auth

    /// POST /login → access token (`user.accessToken`, or legacy `user.token`).
    public static func login(baseURL: URL, username: String, password: String,
                             session: URLSession = .shared) async throws -> String {
        try await loginTokens(baseURL: baseURL, username: username, password: password, session: session).accessToken
    }

    /// POST /login with `x-return-tokens: true` so JWT servers also return the refresh token.
    /// Access tokens on ABS ≥ 2.26 expire (default 1 h); keep the refresh token and use `refreshTokens`.
    public static func loginTokens(baseURL: URL, username: String, password: String,
                                   session: URLSession = .shared) async throws -> ABSAuthTokens {
        var req = URLRequest(url: url(baseURL, path: ["login"]))
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("true", forHTTPHeaderField: "x-return-tokens")
        req.httpBody = try JSONEncoder().encode(["username": username, "password": password])
        let data = try await send(req, session: session)
        return try tokens(from: decode(LoginResponseDTO.self, data))
    }

    /// POST /auth/refresh with `x-refresh-token` → new access (and rotated refresh) token.
    public static func refreshTokens(baseURL: URL, refreshToken: String,
                                     session: URLSession = .shared) async throws -> ABSAuthTokens {
        var req = URLRequest(url: url(baseURL, path: ["auth", "refresh"]))
        req.httpMethod = "POST"
        req.setValue(refreshToken, forHTTPHeaderField: "x-refresh-token")
        let data = try await send(req, session: session)
        return try tokens(from: decode(LoginResponseDTO.self, data))
    }

    private static func tokens(from r: LoginResponseDTO) throws -> ABSAuthTokens {
        guard let access = r.user.accessToken ?? r.user.token, !access.isEmpty else {
            throw ABSError.decoding("login response has no user.accessToken or user.token")
        }
        return ABSAuthTokens(accessToken: access, refreshToken: r.user.refreshToken)
    }

    // MARK: Browse

    /// GET /api/libraries
    public func libraries() async throws -> [ABSLibrary] {
        let r = try Self.decode(LibrariesResponseDTO.self, try await get(["api", "libraries"]))
        return r.libraries.map { ABSLibrary(id: $0.id, name: $0.name, mediaType: $0.mediaType) }
    }

    /// GET /api/libraries/:id/items (server always returns minified items: chapters/audioFiles empty).
    public func books(libraryId: String) async throws -> [ABSBook] {
        let r = try Self.decode(LibraryItemsResponseDTO.self, try await get(["api", "libraries", libraryId, "items"]))
        return r.results.filter { ($0.mediaType ?? "book") == "book" }.map { $0.toBook() }
    }

    /// GET /api/libraries/:id/collections
    public func collections(libraryId: String) async throws -> [ABSCollection] {
        let r = try Self.decode(CollectionsResponseDTO.self, try await get(["api", "libraries", libraryId, "collections"]))
        return r.results.map { ABSCollection(id: $0.id, name: $0.name, bookIds: ($0.books ?? []).map(\.id)) }
    }

    /// GET /api/libraries/:id/authors — every author of the library, with bio and photo path when set.
    public func authors(libraryId: String) async throws -> [ABSAuthor] {
        try Self.decode(AuthorsResponseDTO.self, try await get(["api", "libraries", libraryId, "authors"])).authors
    }

    /// GET /api/authors/:id — one author (a fresh description after it was edited on the server).
    public func author(id: String) async throws -> ABSAuthor {
        try Self.decode(ABSAuthor.self, try await get(["api", "authors", id]))
    }

    /// GET /api/authors/:id/image (optionally resized with `width`) → image bytes, nil when the author has no photo (404).
    public func authorImage(authorId: String, width: Int? = nil) async throws -> Data? {
        do {
            return try await get(["api", "authors", authorId, "image"],
                                 query: width.map { [URLQueryItem(name: "width", value: String($0))] } ?? [])
        } catch ABSError.http(404) {
            return nil
        }
    }

    /// GET /api/items/:id?expanded=1 — chapters and audio files (excluded files dropped, sorted by index).
    public func book(id: String) async throws -> ABSBook {
        let data = try await get(["api", "items", id], query: [URLQueryItem(name: "expanded", value: "1")])
        return try Self.decode(LibraryItemDTO.self, data).toBook()
    }

    /// GET /api/items/:id/file/:ino/download → written to `to` (parent folders created, existing file replaced).
    public func downloadAudioFile(itemId: String, ino: String, to destination: URL) async throws {
        let req = request(["api", "items", itemId, "file", ino, "download"])
        let (tmp, response) = try await session.download(for: req)
        defer { try? FileManager.default.removeItem(at: tmp) }
        try Self.check(response)
        let fm = FileManager.default
        try fm.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        if fm.fileExists(atPath: destination.path) { try fm.removeItem(at: destination) }
        try fm.moveItem(at: tmp, to: destination)
    }

    /// GET /api/items/:id/cover (optionally resized server-side with `width`) → image bytes.
    /// Throws `ABSError.http(404)` when the book has no cover.
    public func cover(itemId: String, width: Int? = nil) async throws -> Data {
        try await get(["api", "items", itemId, "cover"],
                      query: width.map { [URLQueryItem(name: "width", value: String($0))] } ?? [])
    }

    // MARK: Progress

    /// GET /api/me → the user's progress for every book (podcast episode progress is skipped).
    /// GET /api/me/listening-stats — listening across all of the user's devices (server-side stats).
    public func listeningStats() async throws -> ABSListeningStats {
        try Self.decode(ABSListeningStats.self, try await get(["api", "me", "listening-stats"]))
    }

    public func mediaProgress() async throws -> [ABSProgress] {
        let me = try Self.decode(MeResponseDTO.self, try await get(["api", "me"]))
        return (me.mediaProgress ?? []).compactMap { p in
            guard p.episodeId == nil, let id = p.libraryItemId else { return nil }
            return ABSProgress(libraryItemId: id, currentTime: p.currentTime ?? 0, duration: p.duration ?? 0,
                               progress: p.progress ?? 0, isFinished: p.isFinished ?? false, lastUpdate: p.lastUpdate ?? 0)
        }
    }

    /// GET /api/me/progress/:id — nil when the user has no progress for the item (404).
    public func progress(itemId: String) async throws -> ABSProgress? {
        let data: Data
        do {
            data = try await get(["api", "me", "progress", itemId])
        } catch ABSError.http(404) {
            return nil
        }
        let p = try Self.decode(MediaProgressDTO.self, data)
        return ABSProgress(libraryItemId: p.libraryItemId ?? itemId, currentTime: p.currentTime ?? 0,
                           duration: p.duration ?? 0, progress: p.progress ?? 0,
                           isFinished: p.isFinished ?? false, lastUpdate: p.lastUpdate ?? 0)
    }

    /// PATCH /api/me/progress/:id {currentTime, duration, progress, isFinished}.
    /// Note (MediaProgress.applyProgressUpdate): sending isFinished=false for a finished book resets it to 0.
    public func updateProgress(_ p: ABSProgress) async throws {
        var req = request(["api", "me", "progress", p.libraryItemId])
        req.httpMethod = "PATCH"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONEncoder().encode(
            ProgressUpdateDTO(currentTime: p.currentTime, duration: p.duration, progress: p.progress, isFinished: p.isFinished))
        _ = try await Self.send(req, session: session)
    }

    /// POST /api/session/local. Re-sending the same id updates that session on the server (no duplicate),
    /// and the server also updates media progress unless its progress is newer than the session's updatedAt.
    public func syncLocalSession(_ s: ListeningSession, deviceName: String) async throws {
        var req = request(["api", "session", "local"])
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONEncoder().encode(Self.localSessionBody(s, deviceName: deviceName, timeZone: .current))
        _ = try await Self.send(req, session: session)
    }

    static func localSessionBody(_ s: ListeningSession, deviceName: String, timeZone: TimeZone) -> LocalSessionDTO {
        let updatedAt = Int64((s.date.timeIntervalSince1970 * 1000).rounded())
        let startedAt = updatedAt - Int64((max(0, s.timeListening) * 1000).rounded())
        let d = sessionDateFields(s.date, timeZone: timeZone)
        return LocalSessionDTO(
            id: s.id, libraryItemId: s.libraryItemId, mediaType: "book",
            displayTitle: s.displayTitle, displayAuthor: s.displayAuthor, duration: s.duration,
            playMethod: 3, mediaPlayer: clientName,
            timeListening: s.timeListening, startTime: s.startTime, currentTime: s.currentTime,
            startedAt: startedAt, updatedAt: updatedAt, date: d.date, dayOfWeek: d.dayOfWeek,
            deviceInfo: .init(deviceId: "ivox-" + deviceName.lowercased().replacingOccurrences(of: " ", with: "-"),
                              clientName: clientName, clientVersion: clientVersion,
                              manufacturer: "Apple", model: deviceName, deviceName: deviceName))
    }

    /// ABS stores session `date` as "YYYY-MM-DD" and `dayOfWeek` as the English weekday name.
    static func sessionDateFields(_ date: Date, timeZone: TimeZone) -> (date: String, dayOfWeek: String) {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = timeZone
        f.dateFormat = "yyyy-MM-dd"
        let day = f.string(from: date)
        f.dateFormat = "EEEE"
        return (day, f.string(from: date))
    }

    // MARK: Plumbing

    private static func url(_ base: URL, path: [String], query: [URLQueryItem] = []) -> URL {
        var u = base
        for p in path { u.append(path: p) }   // percent-encodes each component
        if !query.isEmpty { u.append(queryItems: query) }
        return u
    }

    private func request(_ path: [String], query: [URLQueryItem] = []) -> URLRequest {
        var req = URLRequest(url: Self.url(baseURL, path: path, query: query))
        if let token { req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        return req
    }

    private func get(_ path: [String], query: [URLQueryItem] = []) async throws -> Data {
        try await Self.send(request(path, query: query), session: session)
    }

    private static func send(_ req: URLRequest, session: URLSession) async throws -> Data {
        let (data, response) = try await session.data(for: req)
        try check(response)
        return data
    }

    private static func check(_ response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse else { throw ABSError.http(-1) }
        switch http.statusCode {
        case 200..<300: return
        case 401: throw ABSError.unauthorized
        default: throw ABSError.http(http.statusCode)
        }
    }

    private static func decode<T: Decodable>(_ type: T.Type, _ data: Data) throws -> T {
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw ABSError.decoding("\(T.self): \(error)")
        }
    }
}
