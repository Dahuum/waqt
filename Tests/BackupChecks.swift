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
