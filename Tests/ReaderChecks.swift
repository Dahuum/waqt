import Foundation

@main
enum ReaderChecks {
    static func main() throws {
        let raw = try String(contentsOfFile: "Resources/Warsh.txt", encoding: .utf8)
        guard let corpus = WarshText(source: raw) else { fatalError("Invalid Warsh resource") }
        var bytes = Data(raw.utf8)
        precondition(WarshText.verified(bytes) != nil)
        bytes[1] ^= 1
        precondition(WarshText.verified(bytes) == nil)
        let lines = raw.split(separator: "\n")
        precondition(lines.count == 6214)
        let index = WarshIndex(corpus)
        precondition(index.search("٢:١") == [8])
        precondition(index.search("114:6") == [6214])
        precondition(index.search("1:8").isEmpty && index.search("0:0").isEmpty)
        precondition(index.search("الحمد لله رب العالمين").contains(1))
        precondition(index.search("بِسْمِ الله").contains(1))
        precondition(index.search("الرحيم الحمد").contains(1))
        precondition(!index.search("العالمين الرحمن").contains(1))
        precondition(index.search("ربكمَا تكذبان").count == 31)
        precondition(index.search("فبأي آلاء ربكما تكذبان").count == 31)
        let repeated = Concordance(index.occurrences("ربكما تكذبان"))
        precondition(repeated.total == 31 && repeated.hits.count == 31 && repeated.counts == [54: 31])
        let same = Concordance(index.occurrences("الله", sameLetters: true))
        precondition(same.total == 2153 && same.hits.count == 1564)
        precondition(same.hits.first(where: { $0.id == 5473 })?.spans.count == 6)
        precondition(same.counts.values.reduce(0, +) == same.total)
        precondition(index.occurrences("الحمد لله رب العالمين", sameLetters: true).allSatisfy { $0.id != 1 })
        precondition(index.occurrences("الحمد لله رب العلمين", sameLetters: true).contains { $0.id == 1 })
        precondition(index.occurrences("الرحيم الحمد").first?.spans.first == 3..<5)
        let refrain = index.search("55:11")[0]
        let whole = index.groups(.whole, length: 1)
        precondition(whole[0].includes(surah: 54, acrossSurahs: false))
        precondition(!whole[0].includes(surah: 54, acrossSurahs: true))
        precondition(!whole[0].includes(surah: 0, acrossSurahs: false))
        precondition(whole.contains { $0.includes(surah: nil, acrossSurahs: true) })
        precondition(whole.count == 90 && whole.reduce(0) { $0 + $1.total } == 252)
        precondition(whole.first?.total == 31 && whole.first?.hits.first?.id == refrain)
        precondition(index.groups(.whole, length: 1, source: refrain).count == 1)
        precondition(index.groups(.whole, length: 1, source: 1).isEmpty)
        precondition(index.groups(.opening, length: 3).count == 519)
        precondition(index.groups(.ending, length: 3).count == 633)
        let triples = index.groups(.anywhere, length: 3)
        precondition(triples.count == 5895)
        precondition(triples.contains { $0.total > $0.hits.count })
        precondition(index.groups(.anywhere, length: 24).count == 1)
        precondition(index.groups(.anywhere, length: 25).isEmpty)
        precondition(index.occurrences("ربكما تكذبان", position: .whole).isEmpty)
        precondition(index.occurrences("ربكما تكذبان", position: .ending).count == 31)
        precondition(index.occurrences("فبأي آلاء", position: .opening).count == 32)
        precondition(index.occurrences("فبأي آلاء ربكما تكذبان", position: .whole).count == 31)
        let related = index.related(to: refrain)
        let sharedRuns = index.sharedRuns(to: refrain)
        precondition(sharedRuns.first?.spans.first?.count == 4)
        precondition(!related.contains(refrain) && related.count >= 30)
        precondition(index.search("test").isEmpty && index.search("    ").isEmpty)
        for id in 1...6214 {
            precondition(index.search(corpus.text(at: id)).contains(id), "Missing verse \(id)")
        }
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
        precondition(WarshText.matchingSurahs("١١٤") == [113])
        precondition(WarshText.matchingSurahs("1:1").isEmpty)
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
