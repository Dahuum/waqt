import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// A real request path through the same Swift code used by the account screen.
/// Synthetic addresses are delivered only to the isolated local Mailpit inbox.
@main enum LocalAccountChecks {
    static func main() async throws {
        let key = ProcessInfo.processInfo.environment["LOCAL_PUBLIC"] ?? ""
        guard let client = AwdahCloud(host: "local", key: key),
              client.base.absoluteString == "http://127.0.0.1:54321" else { fatalError("Local stack required") }
        let first = try await login(client)
        let second = try await login(client)
        let initial = try await client.send(.fetch, token: first)
        guard try AwdahCloud.row(initial, required: false) == nil else { fatalError("Unexpected new backup") }
        var plan = MurajaaPlan()
        plan.grade(Passage(id: 1), .rusty, at: Date(), difficulty: 2, prayer: "local journal")
        plan.readingPlace = 6214
        let snapshot = try plan.backupProgress()
        let data = try await client.send(.save(snapshot,nil),token:first)
        let backup = try AwdahCloud.row(data,required:true)!
        let hidden = try await client.send(.fetch,token:second)
        guard try AwdahCloud.row(hidden,required:false) == nil else { fatalError("User isolation failed") }
        for op in [AwdahCloud.Operation.delete(backup.revision), .save(snapshot,backup.revision)] {
            let rows = try await client.send(op,token:second)
            guard try AwdahCloud.row(rows,required:false) == nil else { fatalError("Foreign write allowed") }
        }
        let updated = try await client.send(.save(snapshot,backup.revision),token:first)
        let latest = try AwdahCloud.row(updated,required:true)!
        precondition(backup.revision != latest.revision)
        let stale = try await client.send(.delete(backup.revision),token:first)
        do {
            _ = try AwdahCloud.row(stale,required:true)
            fatalError("Stale delete accepted")
        } catch AwdahCloud.Failure.changed {}
        let restored = try await client.send(.fetch,token:first)
        let progress = try AwdahCloud.row(restored,required:true)!.progress
        let candidate = try MurajaaPlan().previewRestore(progress,format:1)
        precondition(candidate.readingPlace == 6214 && candidate.reviews[1]?.difficulty == 2)
        print("Two local accounts, isolation, save, restore and stale revision checks passed.")
        _ = try await client.send(.removeAccount,token:first)
        _ = try await client.send(.removeAccount,token:second)
        print("Both synthetic accounts deleted.")
    }

    static func login(_ client: AwdahCloud) async throws -> String {
        let email = "test-\(UUID().uuidString.lowercased())@example.com"
        _ = try await client.send(.requestCode(email))
        let inbox = URL(string:"http://127.0.0.1:54324/api/v1/")!
        for _ in 0..<20 {
            try await Task.sleep(nanoseconds: 350_000_000)
            let (bytes,_) = try await URLSession.shared.data(from:inbox.appendingPathComponent("messages"))
            let response = try JSONSerialization.jsonObject(with: bytes) as? [String:Any]
            for mail in response?["messages"] as? [[String:Any]] ?? [] {
                guard let to = mail["To"] as? [[String:Any]], to.first?["Address"] as? String == email,
                      let id = mail["ID"] as? String else { continue }
                let (body,_) = try await URLSession.shared.data(from:inbox.appendingPathComponent("message/"+id))
                let detail = try JSONSerialization.jsonObject(with:body) as? [String:Any]
                guard let html = detail?["HTML"] as? String,
                      let digits = html.range(of: #"[0-9]{6}"#, options:.regularExpression) else { continue }
                let code = String(html[digits])
                let result = try await client.send(.verify(email,code))
                return try JSONDecoder().decode(AwdahCloud.Session.self,from:result).access_token
            }
        }
        fatalError("Local sign-in email not received")
    }
}
