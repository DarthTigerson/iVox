import Foundation
import Security

public struct ServerConfig: Codable, Sendable, Equatable {
    public var baseURL: URL
    public var username: String
    public init(baseURL: URL, username: String) { self.baseURL = baseURL; self.username = username }
}

/// Where tokens live. The app uses `KeychainStore`; tests use memory.
public protocol SecretStore: Sendable {
    func get(_ key: String) -> String?
    func set(_ value: String?, for key: String) throws
}

public struct KeychainStore: SecretStore {
    public let service: String
    public init(service: String = "app.ivox.abs") { self.service = service }

    private func query(_ key: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: key]
    }

    public func get(_ key: String) -> String? {
        var q = query(key)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public func set(_ value: String?, for key: String) throws {
        SecItemDelete(query(key) as CFDictionary)
        guard let value else { return }
        var q = query(key)
        q[kSecValueData as String] = Data(value.utf8)
        // Development builds are ad-hoc signed, so the signature changes on every build and a per-app ACL
        // makes macOS prompt for the login password again. An open ACL lets any iVox build read it without
        // prompting (trade-off: other apps running as this user could read this ABS token too).
        var access: SecAccess?
        if SecAccessCreate("iVox Audiobookshelf token" as CFString, nil, &access) == errSecSuccess, let access {
            q[kSecAttrAccess as String] = access
        }
        let status = SecItemAdd(q as CFDictionary, nil)
        guard status == errSecSuccess else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
    }
}

/// A logged-in connection to one ABS server. Refreshes expired access tokens once and retries.
public actor ABSSession: ProgressService {
    public let config: ServerConfig
    private let secrets: SecretStore
    private let urlSession: URLSession
    /// Keychain reads can show a macOS password prompt, so each secret is read at most once per session.
    private var cache: [String: String?] = [:]

    private func secret(_ key: String) -> String? {
        if let hit = cache[key] { return hit }
        let v = secrets.get(key); cache[key] = v; return v
    }
    private func setSecret(_ value: String?, _ key: String) throws {
        try secrets.set(value, for: key); cache[key] = value
    }

    public static func accessKey(_ base: URL) -> String { "access|\(base.absoluteString)" }
    public static func refreshKey(_ base: URL) -> String { "refresh|\(base.absoluteString)" }

    public init(config: ServerConfig, secrets: SecretStore = KeychainStore(), urlSession: URLSession = .shared) {
        self.config = config; self.secrets = secrets; self.urlSession = urlSession
    }

    public var isLoggedIn: Bool { secret(Self.accessKey(config.baseURL)) != nil }

    public func login(password: String) async throws {
        let t = try await ABSClient.loginTokens(baseURL: config.baseURL, username: config.username, password: password, session: urlSession)
        try store(t)
    }

    /// A permanent API key from ABS settings (no refresh needed).
    public func useAPIKey(_ key: String) throws {
        try setSecret(key, Self.accessKey(config.baseURL))
        try setSecret(nil, Self.refreshKey(config.baseURL))
    }

    public func logout() throws {
        try setSecret(nil, Self.accessKey(config.baseURL))
        try setSecret(nil, Self.refreshKey(config.baseURL))
    }

    /// Current client (for URLs such as covers; may hold an expired token).
    public func client() -> ABSClient {
        ABSClient(baseURL: config.baseURL, token: secret(Self.accessKey(config.baseURL)), session: urlSession)
    }

    public func withClient<T: Sendable>(_ body: @Sendable (ABSClient) async throws -> T) async throws -> T {
        do {
            return try await body(client())
        } catch ABSError.unauthorized {
            guard let refresh = secret(Self.refreshKey(config.baseURL)) else { throw ABSError.unauthorized }
            try store(try await ABSClient.refreshTokens(baseURL: config.baseURL, refreshToken: refresh, session: urlSession))
            return try await body(client())
        }
    }

    private func store(_ t: ABSAuthTokens) throws {
        try setSecret(t.accessToken, Self.accessKey(config.baseURL))
        if let r = t.refreshToken { try setSecret(r, Self.refreshKey(config.baseURL)) }
    }

    // MARK: ProgressService

    public func progress(itemId: String) async throws -> ABSProgress? {
        try await withClient { try await $0.progress(itemId: itemId) }
    }
    public func updateProgress(_ p: ABSProgress) async throws {
        try await withClient { try await $0.updateProgress(p) }
    }
    public func syncLocalSession(_ s: ListeningSession, deviceName: String) async throws {
        try await withClient { try await $0.syncLocalSession(s, deviceName: deviceName) }
    }
}
