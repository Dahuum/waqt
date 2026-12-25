import Foundation

@main
enum LetterChecks {
    static func main() throws {
        let raw = try String(contentsOfFile: "Resources/Warsh.txt", encoding: .utf8)
        guard let corpus = WarshText(source: raw) else { fatalError("Invalid source") }
        let index = WarshIndex(corpus)
        let crossing = index.crossing("العلمين الرحمن", sameLetters: true)
        precondition(crossing == [CrossingHit(first: 1, start: 7, last: 2, stop: 1)])
        precondition(index.crossing("العالمين الرحمن", sameLetters: false) == crossing)
        precondition(index.crossing("العالمين الرحمن", sameLetters: true).isEmpty)
        precondition(index.crossing("الله", sameLetters: false).isEmpty)
        let parts = (1...6214).map { WarshIndex.words(corpus.text(at: $0)).map(String.init) }
        let long = ([parts[0].last!] + parts[1] + [parts[2].first!]).joined(separator: " ")
        precondition(index.crossing(long, sameLetters: true).contains(CrossingHit(first: 1, start: 7, last: 3, stop: 1)))
        for gid in 1..<6214 {
            let query = parts[gid-1].last! + " " + parts[gid].first!
            let expected = CrossingHit(first: gid, start: parts[gid-1].count - 1, last: gid+1, stop: 1)
            let within = Passage.surah(gid) == Passage.surah(gid+1)
            precondition(index.crossing(query, sameLetters: true).contains(expected) == within, "Boundary at \(gid)")
        }
        let matrix = try Data(contentsOf: URL(fileURLWithPath: "build/letters/pairs.bin"))
        precondition(matrix.count == 19_303_791)
        for i in 0..<6214 {
            let scores = index.orderedCounts(i + 1)
            precondition(scores.count == 6214)
            for j in 0..<i {
                precondition(scores[j] == Int(matrix[i * (i - 1) / 2 + j]), "Pair mismatch at \(i+1), \(j+1)")
            }
            if i % 97 == 0 || i == 6213 {
                let hits = index.orderedMatches(i + 1, minimum: 2)
                let expectedIDs = scores.indices.filter { $0 != i && scores[$0] >= 2 }.map { $0 + 1 }
                precondition(hits.map(\.id).sorted() == expectedIDs)
                for hit in hits {
                    precondition(hit.spans.reduce(0) { $0 + $1.count } == scores[hit.id - 1])
                }
            }
        }
        print("Verified all 19,303,791 ordered-word comparisons")
        let catalog = LetterCatalog(corpus: corpus)
        precondition(catalog.wordCount == 77431 && catalog.letterCount == 325147)
        precondition(catalog.forms.count == 35)
        let addresses = try String(contentsOfFile: "build/letters/word-addresses.csv", encoding: .utf8)
        var checked = 0
        for line in addresses.split(separator: "\n").dropFirst() {
            let row = line.split(separator: ",").map { Int($0)! }
            let word = row[0], gid = row[1], start = row[3], end = row[4]
            precondition(catalog.locate(word: word)?.letter == start)
            precondition(Passage.surah(gid) + 1 == row[5])
            let surahStart = MushafIndex.surahs[row[5] - 1]
            precondition(gid - surahStart + 1 == row[6])
            for letter in start...end {
                let a = catalog.locate(letter: letter)!
                precondition(a.gid == gid && a.word == word && a.wordInAyah == row[2])
                precondition(a.letterInWord == letter - start + 1)
                precondition(a.letterInAyah == letter - catalog.firstLetter[word-row[2]] + 1)
                precondition(a.letterInSurah == letter - catalog.firstLetter[catalog.firstWord[surahStart-1]-1] + 1)
                checked += 1
            }
        }
        precondition(checked == 325147 && catalog.locate(letter: 0) == nil && catalog.locate(letter: 325148) == nil)
        precondition(catalog.locate(word: 0) == nil && catalog.locate(word: 77432) == nil)
        var observed = Set<String>()
        precondition(Concordance(index.fragments("الله")).total == 2556)
        precondition(index.fragments("رب العالمين").isEmpty)
        for form in catalog.forms {
            let fragments = index.fragments(form.glyph)
            precondition(Concordance(fragments).total == form.total.occurrences)
            precondition(fragments.map(\.id) == form.entries.map(\.id))
            for (hit, entry) in zip(fragments, form.entries) {
                precondition(hit.spans.count == entry.count.occurrences)
                precondition(Set(hit.spans).count == entry.count.words)
            }
            precondition(form.total.occurrences == form.surahs.values.reduce(0) { $0 + $1.occurrences })
            precondition(form.total.ayat == form.entries.count)
            precondition(form.total.words == form.entries.reduce(0) { $0 + $1.count.words })
            for entry in form.entries {
                observed.insert("\(entry.id),\(form.glyph),\(entry.count.occurrences),\(entry.count.words),1")
            }
        }
        let csv = try String(contentsOfFile: "build/letters/by-gid.csv", encoding: .utf8)
        let expected = Set(csv.split(separator: "\n").dropFirst().map(String.init))
        precondition(observed == expected, "Letter frequencies differ from SQLite")
        for gid in 1...6214 {
            let text = corpus.text(at: gid)
            let words = LetterCatalog.breakdown(text)
            let search = WarshIndex.words(text)
            precondition(words.count == search.count)
            for (word, token) in zip(words,search) {
                precondition(word.units.joined().utf8.elementsEqual(word.text.utf8))
                precondition(word.text.utf8.elementsEqual(token.utf8.dropFirst(token.hasPrefix("۞") ? "۞".utf8.count : 0)))
                precondition(word.units.allSatisfy { $0.unicodeScalars.first?.properties.generalCategory == .otherLetter })
            }
        }
        print("Verified all letter counts by ayah against SQLite and all 77,431 word spans against the reader.")
    }
}
