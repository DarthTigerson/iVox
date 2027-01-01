import Foundation
import IVoxCore

extension AppModel {
    /// "abs.example.com" → "https://abs.example.com"; trailing slash dropped. nil if unusable.
    static func normalizedServerURL(_ raw: String) -> URL? {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }
        if !s.contains("://") { s = "https://" + s }
        while s.hasSuffix("/") { s.removeLast() }
        guard let url = URL(string: s), let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https", url.host != nil else { return nil }
        return url
    }

    /// Restores the Keychain session on launch.
    func restoreSession() async {
        guard let config = serverConfig else { auth = .signedOut; return }
        let s = ABSSession(config: config)
        session = s
        if await s.isLoggedIn {
            auth = .signedIn
            await loadLibrary()
        } else {
            auth = .needsSignIn("Sign in to \(config.baseURL.host ?? "your server") to continue.")
        }
    }

    /// Username + password, or a permanent API key from ABS settings.
    func connect(serverURL raw: String, username: String, password: String, apiKey: String?) async {
        guard let url = Self.normalizedServerURL(raw) else {
            auth = .needsSignIn("That doesn't look like a server address.")
            return
        }
        let config = ServerConfig(baseURL: url, username: username.trimmingCharacters(in: .whitespaces))
        let s = ABSSession(config: config)
        auth = .connecting
        do {
            if let apiKey, !apiKey.isEmpty {
                try await s.useAPIKey(apiKey.trimmingCharacters(in: .whitespacesAndNewlines))
                _ = try await s.withClient { try await $0.libraries() }   // proves the key works
            } else {
                try await s.login(password: password)
            }
            if let old = session, serverConfig?.baseURL != url { try? await old.logout() }
            session = s
            saveServerConfig(config)
            auth = .signedIn
            await loadLibrary()
            if auth == .signedIn { selection = .library }
            await syncPluggedInDevice()
        } catch {
            try? await s.logout()
            auth = .needsSignIn(Self.describe(error, signingIn: true))
        }
    }

    func signOut() async {
        try? await session?.logout()
        session = nil
        auth = .signedOut
        libraries = []; books = []; collections = []; authors = []; progress = [:]; coverCache.clear(); authorPhotos.clear()
        selection = .server
    }

    /// Libraries, books of the selected library, and the user's progress.
    func loadLibrary() async {
        guard let session else { return }
        loadingBooks = true
        defer { loadingBooks = false }
        do {
            let libs = try await session.withClient { try await $0.libraries() }.filter { $0.mediaType == "book" }
            libraries = libs
            if selectedLibraryId == nil || !libs.contains(where: { $0.id == selectedLibraryId }) {
                selectedLibraryId = libs.first?.id
                defaults.set(selectedLibraryId, forKey: Keys.libraryId)
            }
            guard let libId = selectedLibraryId else { books = []; return }
            books = try await session.withClient { try await $0.books(libraryId: libId) }
            async let authorsLoaded: Void = loadAuthors(libraryId: libId)
            await loadCollections(libraryId: libId)
            await authorsLoaded
            if let all = try? await session.withClient({ try await $0.mediaProgress() }) {
                progress = Dictionary(all.map { ($0.libraryItemId, $0) }, uniquingKeysWith: { a, b in a.lastUpdate >= b.lastUpdate ? a : b })
            }
            auth = .signedIn
            await refreshServerStats()
            await loadHeroDetail()
        } catch {
            handleServerError(error)
        }
    }

    func selectLibrary(_ id: String) async {
        selectedLibraryId = id
        defaults.set(id, forKey: Keys.libraryId)
        await loadLibrary()
    }

    /// Maps an ABS failure to the right state: expired → sign in again; network → unreachable.
    func handleServerError(_ error: Error) {
        if case ABSError.unauthorized = error {
            auth = .needsSignIn("Your Audiobookshelf session expired. Sign in again.")
        } else if error is URLError {
            auth = .unreachable(Self.describe(error, signingIn: false))
        } else {
            errorMessage = Self.describe(error, signingIn: false)
        }
    }

    static func describe(_ error: Error, signingIn: Bool) -> String {
        switch error {
        case ABSError.unauthorized: return signingIn ? "Wrong username, password or API key." : "Not signed in."
        case ABSError.http(let code): return "The server answered with error \(code)."
        case ABSError.decoding: return "The server's answer wasn't understood. Is this an Audiobookshelf server?"
        case let e as URLError:
            switch e.code {
            case .cannotFindHost, .dnsLookupFailed: return "Can't find that server."
            case .cannotConnectToHost, .timedOut, .networkConnectionLost, .notConnectedToInternet: return "Can't reach the server."
            case .secureConnectionFailed, .serverCertificateUntrusted, .serverCertificateHasBadDate: return "The server's secure connection failed. Try http:// if it has no certificate."
            default: return e.localizedDescription
            }
        case let e as DeviceError: return describe(device: e)
        case let e as PrepError: return "Couldn't convert the book: \(e)"
        default: return error.localizedDescription
        }
    }

    static func describe(device e: DeviceError) -> String {
        switch e {
        case .notAnIPod: return "That disk isn't an iPod."
        case .insufficientSpace(let needed, let free): return "Not enough space on the iPod (needs \(Format.bytes(needed)), \(Format.bytes(free)) free)."
        case .io(let m): return "The iPod couldn't be read or written (\(m)). Was it unplugged?"
        case .unsupportedDatabase(let m), .corruptDatabase(let m): return "The iPod's database can't be used: \(m)"
        }
    }
}
