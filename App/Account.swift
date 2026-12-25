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
    struct Session: Decodable { let access_token: String }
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

    enum Operation {
        case requestCode(String), verify(String, String), fetch, save(Data, UUID?), delete(UUID), logout, removeAccount
    }

    func request(_ operation: Operation, token: String?) throws -> URLRequest {
        let table = "rest/v1/awdah_review_backups"
        var path = table, method = "POST"
        var body: [String: Any]?
        var authorized = true
        switch operation {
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
        if path.hasPrefix(table) && method != "GET" {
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

struct BackupAccountView: View {
    let cloud: AwdahCloud
    @EnvironmentObject private var store: ReviewStore
    @State private var email = ""
    @State private var code = ""
    @State private var sent = false
    @State private var token: String?
    @State private var backup: AwdahCloud.Backup?
    @State private var loaded = false
    @State private var busy = false
    @State private var message = ""
    @State private var confirm: Action?
    private enum Action: String, Identifiable {
        case upload = "Save current progress online"
        case restore = "Replace progress on this device"
        case remove = "Delete online backup"
        case delete = "Delete account and online backup"
        case undo = "Restore the previous device copy"
        var id: String { rawValue }
    }

    var body: some View {
        Form {
            Section {
                Text(cloud.base.host == "127.0.0.1" ? "Local test server" : "Hosted development project")
                    .font(.headline)
                Text("Optional development backup. Sign in with an email code each time you open this screen. Your plan stays usable offline.")
                Text("Saving sends your grades, review dates, listener confirmations, bookmarks and check positions to Supabase. Project administrators can read this data. Recordings, location, prayer journal and practice pairs stay on this device.")
            }
            if token == nil {
                Section("Email sign-in") {
                    TextField("Email", text: $email)
                        .textInputAutocapitalization(.never).keyboardType(.emailAddress)
                        .autocorrectionDisabled().disabled(sent)
                    if sent {
                        SecureField("Email code", text: $code).textContentType(.oneTimeCode).keyboardType(.numberPad)
                        Button("Verify code") { run {
                            let data = try await cloud.send(.verify(email, code))
                            token = try JSONDecoder().decode(AwdahCloud.Session.self, from: data).access_token
                            code = ""
                            try await refresh()
                        } }.disabled(code.isEmpty)
                        Button("Change email or resend") { sent = false; code = "" }
                    } else {
                        Text("Requesting a code creates an account if needed. No progress is uploaded automatically.")
                        Button("Send sign-in code") { run {
                            email = email.trimmingCharacters(in: .whitespacesAndNewlines)
                            _ = try await cloud.send(.requestCode(email))
                            sent = true
                        } }.disabled(!email.contains("@"))
                    }
                }
            } else {
                Section(email) {
                    Button("Refresh online copy") { run { try await refresh() } }
                    if loaded {
                        Text("Device · \(store.plan.reviews.count) graded sections")
                        if let backup, let plan = try? store.plan.previewRestore(backup.progress, format: 1) {
                            Text("Online · \(plan.reviews.count) graded sections · \(plan.heard.count) juz confirmed")
                            Text(backup.date).font(.caption)
                            Button("Restore online copy") { confirm = .restore }
                            Button("Delete online backup", role: .destructive) { confirm = .remove }
                        } else {
                            Text("No online backup")
                        }
                        Button(backup == nil ? "Save online" : "Replace online backup") { confirm = .upload }
                    }
                    Button("Sign out") { run {
                        defer { clear() }
                        _ = try await cloud.send(.logout, token: token)
                    } }
                    Button("Delete account", role: .destructive) { confirm = .delete }
                }
            }
            if store.hasRecovery {
                Button("Recover previous device progress") { confirm = .undo }
            }
            if busy { ProgressView() }
            if !message.isEmpty { Text(message) }
        }
        .disabled(busy)
        .navigationTitle("Progress backup")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Confirm change", isPresented: Binding(
            get: { confirm != nil }, set: { if !$0 { confirm = nil } }
        ), presenting: confirm) { action in
            Button(action.rawValue, role: .destructive) { run { try await perform(action) } }
        } message: { action in
            Text(action == .delete ? "Permanently removes this account and its online backup. Local progress stays here." :
                 action == .restore || action == .undo ? "This replaces local review progress and bookmarks. A recovery copy will be kept." :
                 "This changes your online copy. It cannot be undone.")
        }
    }

    private func clear() {
        token = nil; backup = nil; sent = false; loaded = false; code = ""; email = ""
    }

    private func run(_ work: @escaping @MainActor () async throws -> Void) {
        guard !busy else { return }
        busy = true
        message = ""
        Task { @MainActor in
            defer { busy = false }
            do { try await work() }
            catch AwdahCloud.Failure.changed {
                loaded = false
                message = "The online copy changed. Refresh before choosing which copy to keep."
            } catch AwdahCloud.Failure.expired {
                clear()
                message = "Sign in again to continue."
            } catch {
                loaded = false
                message = "Couldn’t confirm this change. Check your connection or email code. Refresh before retrying."
            }
        }
    }

    private func refresh() async throws {
        let data = try await cloud.send(.fetch, token: token)
        backup = try AwdahCloud.row(data, required: false)
        loaded = true
    }

    private func perform(_ action: Action) async throws {
        switch action {
        case .upload:
            let operation = AwdahCloud.Operation.save(try store.plan.backupProgress(), backup?.revision)
            backup = try AwdahCloud.row(try await cloud.send(operation, token: token), required: true)
            message = "Online backup saved."
        case .restore:
            guard let backup else { throw AwdahCloud.Failure.changed }
            try await refresh()
            guard self.backup?.revision == backup.revision else { throw AwdahCloud.Failure.changed }
            try store.restoreProgress(backup.progress)
            message = "Progress restored."
        case .remove:
            guard let backup else { throw AwdahCloud.Failure.changed }
            _ = try AwdahCloud.row(try await cloud.send(.delete(backup.revision), token: token), required: true)
            self.backup = nil
            message = "Online backup deleted."
        case .delete:
            _ = try await cloud.send(.removeAccount, token: token)
            clear()
            message = "Account deleted."
        case .undo:
            try store.restoreProgress(Data(contentsOf: store.recoveryURL))
            message = "Previous progress restored."
        }
    }
}
#endif
