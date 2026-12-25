import Foundation

@main
enum BackupChecks {
    static func main() throws {
        let first = Passage(id: 1)
        let now = Date()
        var source = MurajaaPlan()
        source.grade(first, .firm, at: now)
        source.grade(first, .rusty, at: now, difficulty: 2, prayer: "Private journal")
        source.readingPlace = 6214
        source.resume(first, at: 3)
        source.noteChecks([2, 4], for: first)
        let data = try source.backupProgress()
        let host = "abcdefghijklmnopqrst"
        let key = "sb_publishable_example0123456789"
        precondition(AwdahCloud(host: host, key: "sb_secret_fake") == nil)
        precondition(AwdahCloud(host: "example.com", key: key) == nil)
        let client = AwdahCloud(host: host, key: key)!
        let revision = UUID()
        typealias Decision = AwdahCloud.SyncDecision
        precondition(Decision.decide(localChanged: false, previous: revision, current: revision) == .unchanged)
        precondition(Decision.decide(localChanged: true, previous: revision, current: revision) == .upload)
        precondition(Decision.decide(localChanged: false, previous: revision, current: UUID()) == .restore)
        precondition(Decision.decide(localChanged: true, previous: revision, current: UUID()) == .conflict)
        precondition(Decision.decide(localChanged: false, previous: revision, current: nil) == .conflict)
        for provider in AwdahCloud.Provider.allCases {
            let url = try client.authorize(provider, challenge: "test")
            precondition(url.host == host + ".supabase.co" && url.path == "/auth/v1/authorize")
            let items = URLComponents(url: url, resolvingAgainstBaseURL: false)!.queryItems!
            precondition(items.contains(URLQueryItem(name: "provider", value: provider.rawValue)))
            precondition(items.contains(URLQueryItem(name: "redirect_to", value: AwdahCloud.callback)))
        }
        precondition(AwdahCloud.callbackCode(URL(string: "awdah://auth/callback?code=abc")!) == "abc")
        for bad in ["awdah://today/callback?code=abc", "awdah://auth/callback?code=a&code=b",
                    "awdah://auth/callback?error=1&code=abc", "https://auth/callback?code=abc"] {
            precondition(AwdahCloud.callbackCode(URL(string: bad)!) == nil)
        }
        let name = try client.request(.saveName("عودة", false), token: "test")
        precondition(name.httpMethod == "POST" && name.url?.path == "/rest/v1/awdah_profiles")
        let patch = try client.request(.saveName("Name", true), token: "test")
        precondition(patch.httpMethod == "PATCH")
        let roundTrip = try JSONDecoder().decode(MurajaaPlan.self, from: JSONEncoder().encode(source)).backupProgress()
        precondition(roundTrip == data)
        let create = try client.request(.save(data, nil), token: "test")
        precondition(create.httpMethod == "POST" && create.url?.query == nil)
        let write = try client.request(.save(data, revision), token: "test")
        precondition(write.httpMethod == "PATCH" && write.url?.query == "revision=eq." + revision.uuidString)
        precondition(write.value(forHTTPHeaderField: "Authorization") == "Bearer test")
        let payload = try JSONSerialization.jsonObject(with: write.httpBody!) as! [String: Any]
        precondition(Array(payload.keys) == ["progress"])
        let removal = try client.request(.delete(revision), token: "test")
        precondition(removal.httpMethod == "DELETE" && removal.url == write.url)
        let signIn = try client.request(.requestCode("test@example.com"), token: nil)
        precondition(signIn.value(forHTTPHeaderField: "Authorization") == nil)
        precondition(signIn.url?.host == host + ".supabase.co")
        let deletion = try client.request(.removeAccount, token: "test")
        precondition(deletion.httpBody == nil && deletion.url?.path == "/functions/v1/delete-account")
        do {
            _ = try client.request(.fetch, token: nil)
            fatalError("Allowed an unauthenticated read")
        } catch AwdahCloud.Failure.expired {}
        do {
            _ = try AwdahCloud.row(Data("[]".utf8), required: true)
            fatalError("Missed a revision conflict")
        } catch AwdahCloud.Failure.changed {}
        let json = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        precondition(Set(json.keys) == ["spots", "samples", "reviews", "heard", "bookmarks",
                                        "active", "readingPlace", "liveChecks"])
        precondition(!String(decoding: data, as: UTF8.self).contains("Private journal"))
        var local = MurajaaPlan()
        local.grade(first, .firm, at: now)
        local.grade(first, .firm, at: now, prayer: "Local")
        let preview = try local.previewRestore(data, format: 1)
        precondition(preview.prayers.first?.prayer == "Local" && preview.prayers.count == 1)
        precondition(preview.reviews[1]?.difficulty == 2 && preview.readingPlace == 6214)
        precondition(preview.active == 1 && preview.bookmarks[1] == 3 && preview.liveChecks?[1] == [2,4])
        precondition(local.readingPlace == nil && local.active == nil)
        precondition((try? local.previewRestore(data, format: 2)) == nil)
        let bad: [String: Any] = ["spots": Array(repeating: 1, count: 60), "active": 2,
                                 "bookmarks": ["1": 6214], "readingPlace": 0,
                                 "liveChecks": ["1": [2, 2]], "heard": ["31": 12],
                                 "reviews": ["1": ["grade": "Rusty", "date": 1, "difficulty": 6214]]]
        for (key, value) in bad {
            var altered = json
            altered[key] = value
            let invalid = try JSONSerialization.data(withJSONObject: altered)
            precondition((try? local.previewRestore(invalid, format: 1)) == nil, key)
        }
        print("Passed snapshot isolation, restore preview and reference validation.")
    }
}
