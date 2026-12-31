import IVoxCore
import SwiftUI

/// Connect to Audiobookshelf: URL + username + password (or an API key). Shows the connected state when signed in.
struct ServerView: View {
    @Environment(AppModel.self) private var model
    @ViewState private var url = ""
    @ViewState private var username = ""
    @ViewState private var password = ""
    @ViewState private var apiKey = ""
    @ViewState private var useAPIKey = false
    @FocusState private var focusedField: Field?

    private enum Field { case url, username, password, apiKey }

    var body: some View {
        Form {
            if model.isLoggedIn, let config = model.serverConfig {
                connectedSection(config)
            } else {
                signInSection
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .frame(maxWidth: 620)
        .frame(maxWidth: .infinity)
        .navigationTitle("Server")
        .onAppear(perform: prefill)
    }

    // MARK: Connected

    @ViewBuilder
    private func connectedSection(_ config: ServerConfig) -> some View {
        Section {
            HStack(spacing: 14) {
                Image(systemName: "server.rack")
                    .font(.system(size: 24))
                    .foregroundStyle(.tint)
                    .frame(width: 48, height: 48)
                    .background(.tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    Text(config.baseURL.host ?? config.baseURL.absoluteString)
                        .font(.system(.title3, design: .serif).weight(.semibold))
                    StatusDot(text: statusText, color: statusColor)
                }
                Spacer()
                Button("Sign Out") { Task { await model.signOut() } }
            }
            .padding(.vertical, 4)
            LabeledContent("Address", value: config.baseURL.absoluteString)
            if !config.username.isEmpty { LabeledContent("User", value: config.username) }
            if case .unreachable(let message) = model.auth {
                HStack {
                    Label(message, systemImage: "wifi.exclamationmark").foregroundStyle(.orange)
                    Spacer()
                    Button("Retry") { Task { await model.loadLibrary() } }
                }
            }
        } header: {
            Text("Audiobookshelf")
        }

        Section("Library") {
            if model.libraries.isEmpty {
                Text(model.loadingBooks ? "Loading…" : "No book libraries on this server.").foregroundStyle(.secondary)
            } else {
                Picker("Show books from", selection: Binding(
                    get: { model.selectedLibraryId ?? "" },
                    set: { id in Task { await model.selectLibrary(id) } })) {
                    ForEach(model.libraries, id: \.id) { Text($0.name).tag($0.id) }
                }
                LabeledContent("Books", value: "\(model.books.count)")
            }
        }
    }

    private var statusText: String {
        if case .unreachable = model.auth { return "Can't reach server" }
        return "Connected"
    }
    private var statusColor: Color {
        if case .unreachable = model.auth { return .orange }
        return .green
    }

    // MARK: Sign in

    @ViewBuilder
    private var signInSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 6) {
                Text("Connect to Audiobookshelf")
                    .font(.system(.title2, design: .serif).weight(.semibold))
                Text("iVox puts your books on the iPod and sends what you listened to back to your server.")
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 6)
        }

        Section {
            TextField("Server address", text: $url, prompt: Text("abs.example.com"))
                .focused($focusedField, equals: .url)
                .textContentType(.URL)
            if useAPIKey {
                SecureField("API key", text: $apiKey, prompt: Text("From Settings → API Keys"))
                    .focused($focusedField, equals: .apiKey)
            } else {
                TextField("Username", text: $username)
                    .focused($focusedField, equals: .username)
                    .textContentType(.username)
                SecureField("Password", text: $password)
                    .focused($focusedField, equals: .password)
                    .textContentType(.password)
                    .onSubmit(connect)
            }
            Toggle("Use an API key instead", isOn: $useAPIKey)
        } footer: {
            VStack(alignment: .trailing, spacing: 10) {
                if case .needsSignIn(let message) = model.auth {
                    Label(message, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                HStack {
                    Text("Your password is only used to get a token, which is kept in the Keychain.")
                        .font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    if model.auth == .connecting { ProgressView().controlSize(.small) }
                    Button("Connect", action: connect)
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.defaultAction)
                        .disabled(!canConnect)
                }
            }
            .padding(.top, 6)
        }
    }

    private var canConnect: Bool {
        guard model.auth != .connecting, AppModel.normalizedServerURL(url) != nil else { return false }
        return useAPIKey ? !apiKey.isEmpty : (!username.isEmpty && !password.isEmpty)
    }

    private func connect() {
        guard canConnect else { return }
        let (u, n, p, k) = (url, username, password, useAPIKey ? apiKey : nil)
        Task {
            await model.connect(serverURL: u, username: n, password: p, apiKey: k)
            if model.isLoggedIn { password = ""; apiKey = "" }
        }
    }

    private func prefill() {
        guard url.isEmpty, let c = model.serverConfig else { focusedField = .url; return }
        url = c.baseURL.absoluteString
        username = c.username
        focusedField = c.username.isEmpty ? .username : .password
    }
}
