import Foundation

@main
enum LetterChecks {
    static func main() throws {
        let raw = try String(contentsOfFile: "Resources/Warsh.txt", encoding: .utf8)
        guard let corpus = WarshText(source: raw) else { fatalError("Invalid source") }
        let catalog = LetterCatalog(corpus: corpus)
        precondition(catalog.wordCount == 77431 && catalog.letterCount == 325147)
        precondition(catalog.forms.count == 35)
        var observed = Set<String>()
        for form in catalog.forms {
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
