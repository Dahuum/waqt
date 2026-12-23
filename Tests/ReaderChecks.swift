import Foundation

@main
enum ReaderChecks {
    static func main() throws {
        let raw = try String(contentsOfFile: "Resources/Warsh.txt", encoding: .utf8)
        guard let corpus = WarshText(source: raw) else { fatalError("Invalid Warsh resource") }
        let lines = raw.split(separator: "\n")
        precondition(lines.count == 6214)
        var expected = 1
        for page in MuhammadiPages.numbers {
            for verse in MuhammadiPages.verses(page) {
                precondition(verse == expected && MuhammadiPages.page(containing: verse) == page)
                expected += 1
            }
        }
        precondition(expected == 6215 && MuhammadiPages.verses(3) == 1...7)
        precondition(WarshText(source: String(raw.dropFirst(500))) == nil)
        precondition(WarshText(source: raw.replacingOccurrences(of: "﴿3﴾", with: "﴿4﴾")) == nil)
        precondition(WarshText.matchingSurahs("Al Mulk") == [66])
        precondition(WarshText.matchingSurahs("الملك").contains(66))
        precondition(WarshText.matchingSurahs("114") == [113])
        precondition(WarshText.matchingSurahs("").count == 114)
        precondition(corpus.opening(for: 0) == nil && corpus.opening(for: 8) == nil)
        precondition(MushafIndex.names.indices.compactMap { corpus.opening(for: $0) }.count == 112)
        precondition(corpus.opening(for: 1)?.split(separator: " ").count == 4)
        var joined = Array(repeating: "", count: lines.count)
        for p in Passage.all {
            for id in p.first...p.last {
                let part = corpus.text(at: id, within: p)
                precondition(!WarshText.cue(for: part).isEmpty)
                joined[id - 1] += part
            }
        }
        for surah in MushafIndex.names.indices {
            for id in WarshText.range(for: surah) {
                precondition(Passage.surah(id) == surah)
                precondition(joined[id - 1].utf8.elementsEqual(lines[id - 1].utf8))
                precondition(corpus.text(at: id).utf8.elementsEqual(lines[id - 1].utf8))
            }
        }
        var original = MurajaaPlan()
        let passage = Passage(id: 440)
        original.resume(passage, at: passage.last)
        let oldJSON = try JSONEncoder().encode(original)
        precondition(!String(decoding: oldJSON, as: UTF8.self).contains("readingPlace"))
        var upgraded = try JSONDecoder().decode(MurajaaPlan.self, from: oldJSON)
        precondition(upgraded.readingPlace == nil)
        upgraded.readingPlace = 6214
        let persisted = try JSONDecoder().decode(MurajaaPlan.self, from: JSONEncoder().encode(upgraded))
        precondition(persisted.readingPlace == 6214)
        precondition(persisted.next(at: Date()) == passage && persisted.bookmarks == original.bookmarks)
        print("Passed all 6,214 ayat, 114 surahs, 480 thumns, first-word cues, search, migration and bookmarks.")
    }
}
