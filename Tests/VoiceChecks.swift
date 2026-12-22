import Foundation

@main
enum VoiceChecks {
    static func main() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let files = VoiceFiles(directory: folder)
        defer { try? FileManager.default.removeItem(at: folder) }
        let first = Passage(id: 1)
        let last = Passage(id: 480)

        func record(_ content: String, in passage: Passage) throws {
            let url = try files.newDraft(in: passage)
            try Data(content.utf8).write(to: url)
        }
        func contents(_ take: VoiceTake, in passage: Passage) throws -> String {
            try String(contentsOf: files.url(for: take, in: passage), encoding: .utf8)
        }
        func check(_ condition: @autoclosure () throws -> Bool, line: Int = #line) throws {
            guard try condition() else { fatalError("Voice check failed at line \(line)") }
        }
        try check(files.passages().isEmpty)
        try record("baseline", in: first)
        try record("unrelated", in: last)
        try check(files.passages() == [first, last])
        try check(VoiceFiles(directory: folder).takes(in: first) == [.draft])
        do {
            _ = try files.newDraft(in: first)
            fatalError("Existing draft could be overwritten")
        } catch CocoaError.fileWriteFileExists {}
        try files.saveDraft(in: first)
        try record("later", in: first)
        try files.saveDraft(in: first)
        try record("discard", in: first)
        try check(files.takes(in: first) == [.draft, .first, .latest])
        try files.delete(.draft, in: first)
        try record("", in: first)
        do {
            try files.saveDraft(in: first)
            fatalError("Empty draft replaced a saved recording")
        } catch CocoaError.fileReadCorruptFile {}
        try check(contents(.latest, in: first) == "later")
        try files.delete(.draft, in: first)
        try record("third", in: first)
        try files.saveDraft(in: first)
        try check(contents(.first, in: first) == "baseline")
        try check(contents(.latest, in: first) == "third")
        try check(files.takes(in: first) == [.first, .latest])
        try files.delete(.first, in: first)
        try check(contents(.first, in: first) == "third")
        try check(files.takes(in: first) == [.first])
        try files.delete(.first, in: first)
        try check(files.passages() == [last])
        try check(contents(.draft, in: last) == "unrelated")
        try files.delete(.draft, in: last)
        try check(files.passages().isEmpty)
        print("Passed private draft recovery, discard, invalid save, comparison, replacement, isolation and deletion.")
    }
}
