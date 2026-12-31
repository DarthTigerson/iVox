import Foundation
import Testing
@testable import IVoxCore

final class MemorySecrets: SecretStore, @unchecked Sendable {
    private let lock = NSLock()
    private var values: [String: String] = [:]
    func get(_ key: String) -> String? { lock.withLock { values[key] } }
    func set(_ value: String?, for key: String) throws { lock.withLock { values[key] = value } }
}

private func loginBody(access: String, refresh: String?) -> Data {
    var user: [String: Any] = ["id": "u1", "username": "thomas", "accessToken": access]
    if let refresh { user["refreshToken"] = refresh }
    return try! JSONSerialization.data(withJSONObject: ["user": user])
}

@Test func loginStoresTokensAndReportsLoggedIn() async throws {
    let (base, urlSession) = ABSMockURLProtocol.make { req in
        req.path == "/login" ? ABSMockResponse(body: loginBody(access: "a1", refresh: "r1")) : ABSMockResponse(status: 404)
    }
    let secrets = MemorySecrets()
    let s = ABSSession(config: ServerConfig(baseURL: base, username: "thomas"), secrets: secrets, urlSession: urlSession)
    #expect(await s.isLoggedIn == false)
    try await s.login(password: "pw")
    #expect(await s.isLoggedIn)
    #expect(secrets.get(ABSSession.accessKey(base)) == "a1")
    #expect(secrets.get(ABSSession.refreshKey(base)) == "r1")
}

@Test func expiredAccessTokenIsRefreshedOnceAndRetried() async throws {
    let (base, urlSession) = ABSMockURLProtocol.make { req in
        switch req.path {
        case "/auth/refresh":
            return req.headers["x-refresh-token"] == "r1" ? ABSMockResponse(body: loginBody(access: "a2", refresh: "r2")) : ABSMockResponse(status: 401)
        case "/api/libraries":
            return req.headers["Authorization"] == "Bearer a2"
                ? ABSMockResponse(body: Data(#"{"libraries":[{"id":"l1","name":"Books","mediaType":"book"}]}"#.utf8))
                : ABSMockResponse(status: 401)
        default: return ABSMockResponse(status: 404)
        }
    }
    let secrets = MemorySecrets()
    try secrets.set("a1", for: ABSSession.accessKey(base))
    try secrets.set("r1", for: ABSSession.refreshKey(base))
    let s = ABSSession(config: ServerConfig(baseURL: base, username: "thomas"), secrets: secrets, urlSession: urlSession)
    let libs = try await s.withClient { try await $0.libraries() }
    #expect(libs.map(\.id) == ["l1"])
    #expect(secrets.get(ABSSession.accessKey(base)) == "a2")
    #expect(secrets.get(ABSSession.refreshKey(base)) == "r2")
}

@Test func apiKeyWithoutRefreshSurfacesUnauthorized() async throws {
    let (base, urlSession) = ABSMockURLProtocol.make { _ in ABSMockResponse(status: 401) }
    let s = ABSSession(config: ServerConfig(baseURL: base, username: ""), secrets: MemorySecrets(), urlSession: urlSession)
    try await s.useAPIKey("key")
    await #expect(throws: ABSError.unauthorized) { try await s.withClient { try await $0.libraries() } }
}

@Test func logoutClearsTokens() async throws {
    let secrets = MemorySecrets()
    let base = URL(string: "https://abs.example")!
    let s = ABSSession(config: ServerConfig(baseURL: base, username: "t"), secrets: secrets)
    try await s.useAPIKey("key")
    try await s.logout()
    #expect(await s.isLoggedIn == false)
    #expect(secrets.get(ABSSession.accessKey(base)) == nil)
}

final class CountingSecrets: SecretStore, @unchecked Sendable {
    private let lock = NSLock()
    private var values: [String: String] = [:]
    private(set) var reads = 0
    func get(_ key: String) -> String? { lock.withLock { reads += 1; return values[key] } }
    func set(_ value: String?, for key: String) throws { lock.withLock { values[key] = value } }
}

/// Each Keychain read can show a macOS password prompt, so read each secret at most once per session.
@Test func sessionReadsEachSecretOnlyOnce() async throws {
    let secrets = CountingSecrets()
    let base = URL(string: "https://abs.example")!
    try secrets.set("a1", for: ABSSession.accessKey(base))
    let s = ABSSession(config: ServerConfig(baseURL: base, username: "t"), secrets: secrets)
    for _ in 0..<5 { _ = await s.isLoggedIn; _ = await s.client() }
    #expect(secrets.reads == 1)
}
