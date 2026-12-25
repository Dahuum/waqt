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
        let email = "return-\(UUID().uuidString.lowercased())@example.com"
        let first = try await login(client,email:email)
        let second = try await login(client)
        let profileData = try await client.send(.saveName("Test Reader", false), token: first)
        let profiles = try JSONDecoder().decode([AwdahCloud.Profile].self, from: profileData)
        precondition(profiles.count == 1 && profiles[0].display_name == "Test Reader")
        let otherData = try await client.send(.profile, token: second)
        let otherProfiles = try JSONDecoder().decode([AwdahCloud.Profile].self, from: otherData)
        precondition(otherProfiles.isEmpty)
        _ = try await client.send(.saveName("عودة", true), token: first)
        let initial = try await client.send(.fetch, token: first)
        guard try AwdahCloud.row(initial, required: false) == nil else { fatalError("Unexpected new backup") }
        var plan = MurajaaPlan()
        plan.grade(Passage(id: 1), .firm, at: Date())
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
        _ = try await client.send(.logout,token:first)
        // Production OTP limits can be longer than the local test interval.
        try await Task.sleep(nanoseconds: 61_000_000_000)
        let returning = try await login(client,email:email)
        let savedName = try await client.send(.profile, token: returning)
        let afterLogin = try JSONDecoder().decode([AwdahCloud.Profile].self, from: savedName)
        precondition(afterLogin.first?.display_name == "عودة")
        let restored = try await client.send(.fetch,token:returning)
        let progress = try AwdahCloud.row(restored,required:true)!.progress
        precondition(!String(decoding: progress, as: UTF8.self).contains("local journal"))
        var device = MurajaaPlan()
        device.savePair(3, 7)
        device.grade(Passage(id: 2), .firm, at: Date())
        device.grade(Passage(id: 2), .rusty, at: Date(), prayer: "private on this device")
        let candidate = try device.previewRestore(progress,format:1)
        precondition(candidate.prayers.first?.prayer == "private on this device")
        precondition(candidate.practicePairs.first?.id == "3-7")
        precondition(candidate.readingPlace == 6214 && candidate.reviews[1]?.difficulty == 2)
        print("Two local accounts, isolation, save, restore and stale revision checks passed.")
        _ = try await client.send(.removeAccount,token:returning)
        _ = try await client.send(.removeAccount,token:second)
        print("Both synthetic accounts deleted.")
    }

    static func login(_ client: AwdahCloud, email: String = "test-\(UUID().uuidString.lowercased())@example.com") async throws -> String {
        let inboxURL = URL(string: "http://127.0.0.1:54324/api/v1/messages")!
        let (old,_) = try await URLSession.shared.data(from:inboxURL)
        let oldData = try JSONSerialization.jsonObject(with:old) as? [String:Any]
        let previous = Set((oldData?["messages"] as? [[String:Any]] ?? []).compactMap { $0["ID"] as? String })
        _ = try await client.send(.requestCode(email))
        let inbox = URL(string:"http://127.0.0.1:54324/api/v1/")!
        for _ in 0..<20 {
            try await Task.sleep(nanoseconds: 350_000_000)
            let (bytes,_) = try await URLSession.shared.data(from:inbox.appendingPathComponent("messages"))
            let response = try JSONSerialization.jsonObject(with: bytes) as? [String:Any]
            for mail in response?["messages"] as? [[String:Any]] ?? [] {
                guard let to = mail["To"] as? [[String:Any]], to.first?["Address"] as? String == email,
                      let id = mail["ID"] as? String, !previous.contains(id) else { continue }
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
