import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

// A local endpoint is available only in simulator development builds. The app never accepts a privileged key.
struct AwdahCloud {
    let base: URL
    let key: String
    static let configured: AwdahCloud? = {
        #if DEBUG
        let info = Bundle.main.infoDictionary
        return AwdahCloud(host: info?["AwdahProject"] as? String ?? "",
                          key: info?["AwdahPublishable"] as? String ?? "")
        #else
        return nil
        #endif
    }()

    init?(host: String, key: String) {
        #if DEBUG && (targetEnvironment(simulator) || os(macOS) || os(Linux))
        if host == "local" {
            guard key.hasPrefix("sb_publishable_"), key.count > 25 else { return nil }
            self.base = URL(string: "http://127.0.0.1:54321")!
            self.key = key
            return
        }
        #endif
        guard host.range(of: #"^[a-z0-9]{20}$"#, options: .regularExpression) != nil,
              key.range(of: #"^sb_publishable_[A-Za-z0-9_-]{12,}$"#, options: .regularExpression) != nil,
              let url = URL(string: "https://" + host + ".supabase.co") else { return nil }
        base = url
        self.key = key
    }

    enum Failure: Error { case rejected, changed, expired }
    struct Session: Decodable {
        struct Identity: Decodable { let id: UUID; let email: String? }
        let access_token: String
        let refresh_token: String
        let expires_in: Int
        let user: Identity
    }

    enum Provider: String, CaseIterable { case apple, google }
    static let callback = "awdah://auth/callback"
    func authorize(_ provider: Provider, challenge: String) throws -> URL {
        var parts = URLComponents(url: base.appendingPathComponent("auth/v1/authorize"), resolvingAgainstBaseURL: false)
        parts?.queryItems = [
            URLQueryItem(name: "provider", value: provider.rawValue),
            URLQueryItem(name: "redirect_to", value: Self.callback),
            URLQueryItem(name: "code_challenge", value: challenge),
            URLQueryItem(name: "code_challenge_method", value: "s256")
        ]
        guard let url = parts?.url else { throw Failure.rejected }
        return url
    }

    static func callbackCode(_ url: URL) -> String? {
        guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
              parts.scheme == "awdah", parts.host == "auth", parts.path == "/callback",
              parts.user == nil, parts.password == nil, parts.port == nil, parts.fragment == nil,
              let fields = parts.queryItems, !fields.contains(where: { $0.name == "error" }) else { return nil }
        let codes = fields.filter { $0.name == "code" }
        guard codes.count == 1, let code = codes.first?.value, !code.isEmpty else { return nil }
        return code
    }

    struct Profile: Decodable { let display_name: String }
    struct Providers: Decodable {
        let external: [String: Bool]
    }

    enum SyncDecision: Equatable {
        case unchanged, upload, restore, conflict
        static func decide(localChanged: Bool, previous: UUID, current: UUID?) -> Self {
            guard let current else { return .conflict }
            if current != previous { return localChanged ? .conflict : .restore }
            return localChanged ? .upload : .unchanged
        }
    }
    struct Backup {
        let revision: UUID
        let date: String
        let progress: Data
        init(row: [String: Any]) throws {
            guard let id = row["revision"] as? String, let uuid = UUID(uuidString: id),
                  let stamp = row["updated_at"] as? String,
                  row["format_version"] as? Int == 1,
                  let values = row["progress"] as? [String: Any] else { throw Failure.rejected }
            revision = uuid
            date = stamp
            progress = try JSONSerialization.data(withJSONObject: values)
            _ = try MurajaaPlan().previewRestore(progress, format: 1)
        }
    }

    func verifyConnection() async throws {
        struct Sample: Decodable { let title: String }
        let rows = try JSONDecoder().decode([Sample].self, from: try await send(.connectionTest))
        guard rows.count == 1, rows[0].title == "Awdah connection verified" else { throw Failure.rejected }
    }

    enum Operation {
        case connectionTest
        case providers, exchange(String, String), renew(String), profile, saveName(String, Bool), emailLink(String, String)
        case requestCode(String), verify(String, String), fetch, save(Data, UUID?), delete(UUID), logout, removeAccount
    }

    func request(_ operation: Operation, token: String?) throws -> URLRequest {
        let table = "rest/v1/awdah_review_backups"
        var path = table, method = "POST"
        var body: [String: Any]?
        var authorized = true
        switch operation {
        case .connectionTest:
            path = "rest/v1/todos?select=title&limit=2"
            authorized = false
            method = "GET"
        case .providers:
            authorized = false
            method = "GET"
            path = "auth/v1/settings"
        case .emailLink(let email, let challenge):
            authorized = false
            path = "auth/v1/otp?redirect_to=awdah%3A%2F%2Fauth%2Fcallback"
            body = ["email": email, "create_user": true, "code_challenge": challenge, "code_challenge_method": "s256"]
        case .exchange(let code, let verifier):
            authorized = false
            path = "auth/v1/token?grant_type=pkce"
            body = ["auth_code": code, "code_verifier": verifier]
        case .renew(let refresh):
            authorized = false
            path = "auth/v1/token?grant_type=refresh_token"
            body = ["refresh_token": refresh]
        case .profile:
            path = "rest/v1/awdah_profiles?select=display_name"
            method = "GET"
        case .saveName(let name, let exists):
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, trimmed.unicodeScalars.count <= 70,
                  trimmed.rangeOfCharacter(from: .controlCharacters) == nil else { throw Failure.rejected }
            method = exists ? "PATCH" : "POST"
            path = "rest/v1/awdah_profiles" + (exists ? "?owner_id=not.is.null" : "")
            body = ["display_name": trimmed]
        case .requestCode(let email):
            path = "auth/v1/otp"
            authorized = false
            body = ["email": email, "create_user": true]
        case .verify(let email, let code):
            path = "auth/v1/verify"
            authorized = false
            body = ["email": email, "token": code, "type": "email"]
        case .fetch:
            method = "GET"
        case .save(let data, let revision):
            _ = try MurajaaPlan().previewRestore(data, format: 1)
            body = ["progress": try JSONSerialization.jsonObject(with: data)]
            if let revision {
                path += "?revision=eq." + revision.uuidString
                method = "PATCH"
            }
        case .delete(let revision):
            path += "?revision=eq." + revision.uuidString
            method = "DELETE"
        case .logout: path = "auth/v1/logout?scope=local"
        case .removeAccount: path = "functions/v1/delete-account"
        }
        guard let url = URL(string: "/" + path, relativeTo: base)?.absoluteURL else { throw Failure.rejected }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 25)
        request.httpMethod = method
        request.setValue(key, forHTTPHeaderField: "apikey")
        if authorized {
            guard let token, !token.isEmpty else { throw Failure.expired }
            request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        }
        if path.hasPrefix("rest/v1/") && method != "GET" {
            request.setValue("return=representation", forHTTPHeaderField: "Prefer")
        }
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        return request
    }

    func send(_ operation: Operation, token: String? = nil) async throws -> Data {
        let request = try request(operation, token: token)
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.httpCookieStorage = nil
        let session = URLSession(configuration: config, delegate: NoRedirect(), delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw Failure.rejected }
        if http.statusCode == 401 { throw Failure.expired }
        if http.statusCode == 409 { throw Failure.changed }
        guard (200..<300).contains(http.statusCode) else { throw Failure.rejected }
        return data
    }

    final class NoRedirect: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask,
                        willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                        completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) }
    }

    static func row(_ data: Data, required: Bool) throws -> Backup? {
        guard let rows = try JSONSerialization.jsonObject(with: data) as? [[String: Any]],
              rows.count <= 1 else { throw Failure.rejected }
        if let row = rows.first { return try Backup(row: row) }
        if required { throw Failure.changed }
        return nil
    }
}

#if os(iOS)
import SwiftUI
import AuthenticationServices
import Security
import CryptoKit

private enum AccountSecrets {
    private static func query(_ key: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "com.dahuum.awdah.session",
         kSecAttrAccount as String: key]
    }

    static func read(_ key: String) -> String? {
        var request = query(key)
        request[kSecReturnData as String] = true
        var item: CFTypeRef?
        guard SecItemCopyMatching(request as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func set(_ value: String?, for key: String) throws {
        var request = query(key)
        let status: OSStatus
        if let value {
            let attributes: [String: Any] = [kSecValueData as String: Data(value.utf8),
                kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly]
            let result = SecItemUpdate(request as CFDictionary, attributes as CFDictionary)
            if result == errSecItemNotFound {
                request.merge(attributes) { _, new in new }
                status = SecItemAdd(request as CFDictionary, nil)
            } else { status = result }
        } else {
            status = SecItemDelete(request as CFDictionary)
        }
        guard status == errSecSuccess || (value == nil && status == errSecItemNotFound) else {
            throw AwdahCloud.Failure.rejected
        }
    }
}

@MainActor
private final class SignInWindow: NSObject, ASWebAuthenticationPresentationContextProviding {
    let window: UIWindow
    var browser: ASWebAuthenticationSession?
    init(window: UIWindow) { self.window = window }
    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor { window }
    func open(_ url: URL) async throws -> String {
        defer { browser = nil }
        return try await withCheckedThrowingContinuation { continuation in
            let web = ASWebAuthenticationSession(url: url, callbackURLScheme: "awdah") { response, error in
                if let response, let code = AwdahCloud.callbackCode(response) {
                    continuation.resume(returning: code)
                } else {
                    continuation.resume(throwing: error ?? AwdahCloud.Failure.rejected)
                }
            }
            browser = web
            web.presentationContextProvider = self
            web.prefersEphemeralWebBrowserSession = true
            if !web.start() { continuation.resume(throwing: AwdahCloud.Failure.rejected) }
        }
    }
}

@MainActor
final class AccountCenter: ObservableObject {
    static let shared = AccountCenter()
    @Published private(set) var session: AwdahCloud.Session?
    @Published private(set) var backup: AwdahCloud.Backup?
    @Published private(set) var loaded = false
    @Published private(set) var busy = false
    @Published private(set) var syncing = false
    @Published private(set) var message = ""
    @Published private(set) var hasProfile = false
    @Published var displayName = ""
    @Published var email = ""
    @Published var code = ""
    @Published var sent = false
    private var validUntil = Date.distantPast
    private var pending: Task<Void, Never>?
    private var needsSync = false
    private var accountKey: String { "session." + (AwdahCloud.configured?.base.host ?? "offline") }
    private var linkKey: String { accountKey + ".email" }

    private struct Baseline: Codable {
        let owner: UUID
        let revision: UUID
        let digest: Data
    }
    private var baseline: Baseline? {
        get {
            guard let data = UserDefaults.standard.data(forKey: accountKey + ".sync") else { return nil }
            return try? JSONDecoder().decode(Baseline.self, from: data)
        }
        set {
            let key = accountKey + ".sync"
            if let newValue, let data = try? JSONEncoder().encode(newValue) {
                UserDefaults.standard.set(data, forKey: key)
            } else { UserDefaults.standard.removeObject(forKey: key) }
            syncing = newValue != nil
        }
    }

    private func challenge() throws -> (String, String) {
        var random = [UInt8](repeating: 0, count: 48)
        guard SecRandomCopyBytes(kSecRandomDefault, 48, &random) == errSecSuccess else {
            throw AwdahCloud.Failure.rejected
        }
        func encode(_ data: Data) -> String {
            data.base64EncodedString().replacingOccurrences(of: "+", with: "-")
                .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
        }
        let verifier = encode(Data(random))
        return (verifier, encode(Data(SHA256.hash(data: Data(verifier.utf8)))))
    }

    private func accept(_ data: Data) throws {
        let value = try JSONDecoder().decode(AwdahCloud.Session.self, from: data)
        guard !value.refresh_token.isEmpty, !value.access_token.isEmpty else { throw AwdahCloud.Failure.rejected }
        try AccountSecrets.set(value.refresh_token, for: accountKey)
        try? AccountSecrets.set(nil, for: linkKey)
        if baseline?.owner != value.user.id { baseline = nil }
        session = value
        validUntil = Date().addingTimeInterval(TimeInterval(value.expires_in) - 90)
        syncing = baseline != nil
        email = ""; code = ""; sent = false
    }

    private func access(_ cloud: AwdahCloud) async throws -> String {
        if let session, validUntil > Date() { return session.access_token }
        guard let refresh = AccountSecrets.read(accountKey) else { throw AwdahCloud.Failure.expired }
        try accept(try await cloud.send(.renew(refresh)))
        guard let session else { throw AwdahCloud.Failure.expired }
        return session.access_token
    }

    private func clear() throws {
        try AccountSecrets.set(nil, for: accountKey)
        try? AccountSecrets.set(nil, for: linkKey)
        baseline = nil
        pending?.cancel()
        needsSync = false
        backup = nil; session = nil; loaded = false; displayName = ""; hasProfile = false
        email = ""; code = ""; sent = false
    }

    private func run(_ store: ReviewStore, _ work: @escaping @MainActor (AwdahCloud) async throws -> Void) {
        guard let cloud = AwdahCloud.configured, !busy else { return }
        busy = true
        message = ""
        Task { @MainActor in
            defer {
                busy = false
                if needsSync { needsSync = false; schedule(store) }
            }
            do { try await work(cloud) }
            catch AwdahCloud.Failure.changed {
                baseline = nil
                loaded = false
                message = "Progress changed on another device. Sync paused. Refresh and choose which copy to keep."
            } catch AwdahCloud.Failure.expired {
                validUntil = .distantPast
                message = "Sign in again to continue."
            } catch let error as ASWebAuthenticationSessionError where error.code == .canceledLogin {
                message = "Sign-in cancelled."
            } catch {
                message = "Couldn’t complete the request. Check the connection or sign-in details and try again."
            }
        }
    }

    func checkConnection(_ store: ReviewStore) {
        run(store) { cloud in
            try await cloud.verifyConnection()
            self.message = "Awdah connection verified"
        }
    }

    func requestCode(_ store: ReviewStore) {
        run(store) { cloud in
            self.email = self.email.trimmingCharacters(in: .whitespacesAndNewlines)
            let (verifier, hash) = try self.challenge()
            let previous = AccountSecrets.read(self.linkKey)
            try AccountSecrets.set(verifier, for: self.linkKey)
            do { _ = try await cloud.send(.emailLink(self.email, hash)) }
            catch {
                try AccountSecrets.set(previous, for: self.linkKey)
                throw error
            }
            self.sent = true
        }
    }

    func verify(_ store: ReviewStore) {
        run(store) { cloud in
            try self.accept(try await cloud.send(.verify(self.email, self.code)))
            try await self.refresh(cloud)
        }
    }

    func receive(_ url: URL, store: ReviewStore) {
        guard session == nil, let code = AwdahCloud.callbackCode(url),
              let verifier = AccountSecrets.read(linkKey) else { return }
        run(store) { cloud in
            try self.accept(try await cloud.send(.exchange(code, verifier)))
            try await self.refresh(cloud)
        }
    }

    func social(_ provider: AwdahCloud.Provider, store: ReviewStore) {
        run(store) { cloud in
            let providers = try JSONDecoder().decode(AwdahCloud.Providers.self, from: try await cloud.send(.providers))
            guard providers.external[provider.rawValue] == true else {
                self.message = "\(provider.rawValue.capitalized) sign-in isn’t enabled yet. You can use email."
                return
            }
            guard let window = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
                    .first(where: { $0.activationState == .foregroundActive })?.windows.first(where: \.isKeyWindow)
            else { throw AwdahCloud.Failure.rejected }
            let (verifier, hash) = try self.challenge()
            let presenter = SignInWindow(window: window)
            let code = try await presenter.open(cloud.authorize(provider, challenge: hash))
            try self.accept(try await cloud.send(.exchange(code, verifier)))
            try await self.refresh(cloud)
        }
    }

    private func refresh(_ cloud: AwdahCloud) async throws {
        let token = try await access(cloud)
        let rows = try await cloud.send(.fetch, token: token)
        backup = try AwdahCloud.row(rows, required: false)
        loaded = true
        let profile = try await cloud.send(.profile, token: token)
        let value = try JSONDecoder().decode([AwdahCloud.Profile].self, from: profile).first
        hasProfile = value != nil
        displayName = value?.display_name ?? ""
    }

    func reload(_ store: ReviewStore) { run(store) { try await self.refresh($0) } }

    func editProfile(_ store: ReviewStore) {
        run(store) { cloud in
            let token = try await self.access(cloud)
            let data = try await cloud.send(.saveName(self.displayName, self.hasProfile), token: token)
            guard let saved = try JSONDecoder().decode([AwdahCloud.Profile].self, from: data).first else {
                throw AwdahCloud.Failure.rejected
            }
            self.displayName = saved.display_name
            self.hasProfile = true
            self.message = "Display name saved."
        }
    }

    private func remember(_ progress: Data) {
        guard let backup, let session else { return }
        baseline = Baseline(owner: session.user.id, revision: backup.revision,
                            digest: Data(SHA256.hash(data: progress)))
    }

    func resume(_ store: ReviewStore) {
        guard store.loaded, AwdahCloud.configured != nil, AccountSecrets.read(accountKey) != nil else { return }
        if session == nil {
            run(store) { cloud in
                try await self.refresh(cloud)
                if self.syncing { self.needsSync = true }
            }
        } else { schedule(store) }
    }

    func schedule(_ store: ReviewStore) {
        guard syncing, store.loaded else { return }
        if busy { needsSync = true; return }
        pending?.cancel()
        pending = Task { @MainActor [weak self, weak store] in
            do { try await Task.sleep(nanoseconds: 1_500_000_000) } catch { return }
            guard let self, let store, self.syncing else { return }
            if self.busy { self.needsSync = true; return }
            self.run(store) { cloud in try await self.synchronize(store, cloud) }
        }
    }

    private func synchronize(_ store: ReviewStore, _ cloud: AwdahCloud) async throws {
        let token = try await access(cloud)
        guard let marker = baseline, session?.user.id == marker.owner else { return }
        let fetched = try await cloud.send(.fetch, token: token)
        let online = try AwdahCloud.row(fetched, required: false)
        let progress = try store.plan.backupProgress()
        let changed = Data(SHA256.hash(data: progress)) != marker.digest
        switch AwdahCloud.SyncDecision.decide(localChanged: changed, previous: marker.revision, current: online?.revision) {
        case .unchanged: backup = online
        case .conflict: throw AwdahCloud.Failure.changed
        case .upload:
            let saved = try await cloud.send(.save(progress, marker.revision), token: token)
            backup = try AwdahCloud.row(saved, required: true)
            remember(progress)
        case .restore:
            guard let online else { throw AwdahCloud.Failure.changed }
            try store.restoreProgress(online.progress)
            backup = online
            remember(try store.plan.backupProgress())
        }
    }

    enum Action: String, Identifiable {
        case upload = "Save progress online"
        case restore = "Replace progress on this device"
        case enable = "Save this device’s progress and enable sync"
        case remove = "Delete online backup"
        case delete = "Delete account and online backup"
        case undo = "Restore the previous device copy"
        var id: String { rawValue }
    }

    func stopSync() { baseline = nil; pending?.cancel() }

    func logout(_ store: ReviewStore) {
        run(store) { cloud in
            let token = self.session?.access_token
            try self.clear()
            if let token { _ = try? await cloud.send(.logout, token: token) }
            self.message = "Signed out on this device."
        }
    }

    func perform(_ action: Action, store: ReviewStore) {
        run(store) { cloud in
            if action == .undo {
                self.stopSync()
                try store.restoreProgress(Data(contentsOf: store.recoveryURL))
                self.message = "Previous progress restored. Sync is off."
                return
            }
            let token = try await self.access(cloud)
            switch action {
            case .upload, .enable:
                let progress = try store.plan.backupProgress()
                let saved = try await cloud.send(.save(progress, self.backup?.revision), token: token)
                self.backup = try AwdahCloud.row(saved, required: true)
                if action == .enable || self.syncing {
                    self.remember(progress)
                    self.needsSync = true
                }
                self.message = "Progress saved."
            case .restore:
                guard let backup = self.backup else { throw AwdahCloud.Failure.changed }
                let original = try store.plan.backupProgress()
                try await self.refresh(cloud)
                guard self.backup?.revision == backup.revision,
                      try store.plan.backupProgress() == original else { throw AwdahCloud.Failure.changed }
                try store.restoreProgress(backup.progress)
                if self.syncing { self.remember(try store.plan.backupProgress()) }
                self.message = "Progress restored."
            case .remove:
                guard let backup = self.backup else { throw AwdahCloud.Failure.changed }
                _ = try AwdahCloud.row(try await cloud.send(.delete(backup.revision), token: token), required: true)
                self.stopSync()
                self.backup = nil
                self.message = "Online backup deleted."
            case .delete:
                _ = try await cloud.send(.removeAccount, token: token)
                try self.clear()
                self.message = "Account deleted."
            case .undo: break
            }
        }
    }
}

struct BackupAccountView: View {
    let cloud: AwdahCloud
    @EnvironmentObject private var store: ReviewStore
    @ObservedObject private var account = AccountCenter.shared
    @State private var providers: [String: Bool]?
    @State private var confirm: AccountCenter.Action?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Form {
            if account.busy { ProgressView("Connecting…") }
            if !account.message.isEmpty { Text(account.message).accessibilityLabel(account.message) }
            if account.session == nil {
                signIn
            } else {
                profile
                backup
                Section {
                    Button("Sign out") { account.logout(store) }
                    Button("Delete account", role: .destructive) { confirm = .delete }
                } footer: {
                    Text("Signing out keeps progress on this device. Anyone using this device can view it.")
                }
            }
            if store.hasRecovery {
                Button("Recover previous device progress") { confirm = .undo }
            }
            Section {
                #if DEBUG
                Button("Check connection") { account.checkConnection(store) }
                #endif
                Text(cloud.base.host == "127.0.0.1" ? "Local test server" : "Hosted development project")
            } footer: {
                Text("Saving sends review grades, dates, listener confirmations, bookmarks and check positions to Supabase. Project administrators can read them. Recordings, location, prayer journal and practice pairs stay on this device.")
            }
        }
        .disabled(account.busy)
        #if DEBUG && targetEnvironment(simulator)
        .task {
            if ProcessInfo.processInfo.environment["AWDAH_CAPTURE"] == "Account" {
                account.checkConnection(store)
            }
        }
        .onChange(of: account.message) { message in
            if ProcessInfo.processInfo.environment["AWDAH_CAPTURE"] == "Account" {
                let marker = FileManager.default.temporaryDirectory.appendingPathComponent("awdah-check")
                let result = message == "Awdah connection verified" ? "verified" : "failed"
                try? Data(result.utf8).write(to: marker, options: .atomic)
            }
        }
        #endif
        .task {
            do {
                let response = try await cloud.send(.providers)
                providers = try JSONDecoder().decode(AwdahCloud.Providers.self, from: response).external
            } catch { providers = nil }
        }
        .navigationTitle("Account")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Confirm change", isPresented: Binding(
            get: { confirm != nil }, set: { if !$0 { confirm = nil } }
        ), presenting: confirm) { action in
            Button(action.rawValue, role: .destructive) { account.perform(action, store: store) }
        } message: { action in
            switch action {
            case .delete: Text("Permanently delete your account, profile and online backup? Your local progress stays here.")
            case .restore, .undo: Text("This replaces local review progress and bookmarks. A recovery copy will be kept.")
            case .enable: Text("This uploads the plan on this device, replacing any current online backup. Later changes sync when Awdah is active. If you want the online copy, restore it first.")
            case .upload: Text("Replace any online backup with the current plan on this device?")
            case .remove: Text("Permanently remove the online backup and stop sync? Local progress stays here.")
            }
        }
    }

    private var signIn: some View {
        Group {
            Section {
                if providers?["apple"] == true {
                    Button { account.social(.apple, store: store) } label: {
                        Label("Continue with Apple", systemImage: "apple.logo")
                    }
                }
                if providers?["google"] == true {
                    Button("Continue with Google") { account.social(.google, store: store) }
                }
                Button("Continue offline") { dismiss() }
            } footer: {
                Text("Reading, practice and widgets work without signing in. Signing in does not upload your plan.")
            }
            Section("Sign up or sign in with email") {
                if cloud.base.host != "127.0.0.1" {
                    Text("Development access only. Email delivery is limited to project team addresses.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                TextField("Email", text: $account.email)
                    .textInputAutocapitalization(.never).keyboardType(.emailAddress)
                    .autocorrectionDisabled().disabled(account.sent)
                if account.sent {
                    Text("Open the link on this device or enter the code from your email.")
                    SecureField("Email code", text: $account.code)
                        .textContentType(.oneTimeCode).keyboardType(.numberPad)
                    Button("Verify code") { account.verify(store) }.disabled(account.code.isEmpty)
                    Button("Change email or resend") { account.sent = false; account.code = "" }
                } else {
                    Button("Send sign-in email") { account.requestCode(store) }
                        .disabled(!account.email.contains("@"))
                    Text("This creates an account if needed.").font(.footnote)
                }
            }
        }
    }

    private var profile: some View {
        Section(account.session?.user.email ?? "My profile") {
            TextField("Display name", text: $account.displayName)
            Button("Save display name") { account.editProfile(store) }
                .disabled(account.displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                          account.displayName.unicodeScalars.count > 70)
        }
    }

    private var backup: some View {
        Section {
            Button("Refresh online copy") { account.reload(store) }
            if account.loaded {
                Text("Device · \(store.plan.reviews.count) graded sections")
                if let backup = account.backup, let plan = try? store.plan.previewRestore(backup.progress, format: 1) {
                    Text("Online · \(plan.reviews.count) graded sections · \(plan.heard.count) juz confirmed")
                    Text(backup.date).font(.caption)
                    Button("Restore online copy") { confirm = .restore }
                    Button("Delete online backup", role: .destructive) { confirm = .remove }
                } else { Text("No online backup") }
                Button(account.backup == nil ? "Save online" : "Replace online backup") { confirm = .upload }
                Toggle("Automatic sync", isOn: Binding(get: { account.syncing }, set: {
                    if $0 { confirm = .enable } else { account.stopSync() }
                }))
            }
        } header: { Text("Progress") } footer: {
            Text("Sync checks for changes after edits and when Awdah becomes active. If both copies change it pauses for your decision.")
        }
    }
}
#endif
