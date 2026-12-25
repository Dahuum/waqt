import Foundation

/// Only counts are retained. Re-read the exact scalar sequence when a verse is opened.
struct LetterCatalog {
    struct Count {
        var occurrences = 0
        var words = 0
        var ayat = 0

        mutating func add(_ value: Count) {
            occurrences += value.occurrences
            words += value.words
            ayat += value.ayat
        }
    }

    struct Entry: Identifiable {
        let id: Int // one-based gid
        let count: Count
    }

    struct Form: Identifiable {
        let id: UInt32
        var glyph: String { String(Unicode.Scalar(id)!) }
        var total = Count()
        var surahs = [Int: Count]()
        var entries = [Entry]()
    }

    struct Word: Identifiable {
        let id: Int
        let text: String
        let units: [String]
    }

    let forms: [Form]
    let wordCount: Int
    let letterCount: Int

    // Source order matters. Avoid decomposing precomposed hamza or sorting marks.
    // One-based, inclusive identifiers for this exact edition. Sentinels at the
    // end let us recover all ranges without duplicating the Arabic text.
    let firstWord: [Int]
    let firstLetter: [Int]

    struct Address {
        let gid: Int
        let word: Int
        let letter: Int
        let wordInAyah: Int
        let wordInSurah: Int
        let letterInWord: Int
        let letterInAyah: Int
        let letterInSurah: Int
    }

    private func owner(_ value: Int, in starts: [Int]) -> Int {
        var low = 0, high = starts.count - 1
        while low + 1 < high {
            let mid = (low + high) / 2
            if starts[mid] <= value { low = mid } else { high = mid }
        }
        return low + 1
    }

    func locate(letter: Int) -> Address? {
        guard letter > 0, letter <= letterCount else { return nil }
        let word = owner(letter, in: firstLetter)
        let gid = owner(word, in: firstWord)
        let first = firstWord[gid-1]
        let surahWord = firstWord[MushafIndex.surahs[Passage.surah(gid)]-1]
        return Address(gid: gid, word: word, letter: letter,
                       wordInAyah: word-first+1, wordInSurah: word-surahWord+1,
                       letterInWord: letter-firstLetter[word-1]+1,
                       letterInAyah: letter-firstLetter[first-1]+1,
                       letterInSurah: letter-firstLetter[surahWord-1]+1)
    }

    func locate(word: Int) -> Address? {
        guard word > 0, word <= wordCount else { return nil }
        return locate(letter: firstLetter[word-1])
    }

    static func tokens(_ text: String) -> [String.UnicodeScalarView.SubSequence] {
        text.unicodeScalars.split { scalar in
            switch scalar.properties.generalCategory {
            case .otherLetter, .modifierLetter, .nonspacingMark: return false
            default: return true
            }
        }
    }

    static func breakdown(_ text: String) -> [Word] {
        tokens(text).enumerated().map { index, token in
            var units = [String]()
            for scalar in token {
                if scalar.properties.generalCategory == .otherLetter || units.isEmpty {
                    units.append(String(scalar))
                } else {
                    units[units.count - 1].unicodeScalars.append(scalar)
                }
            }
            return Word(id: index + 1, text: String(String.UnicodeScalarView(token)), units: units)
        }
    }

    init(corpus: WarshText) {
        var wordStarts = [Int](), letterStarts = [Int]()
        var table = [UInt32: Form]()
        var letters = 0
        var words = 0
        for gid in 1...6214 {
            wordStarts.append(words + 1)
            var counts = [UInt32: Count]()
            let surah = Passage.surah(gid)
            for token in Self.tokens(corpus.text(at: gid)) {
                letterStarts.append(letters + 1)
                words += 1
                var seen = Set<UInt32>()
                for scalar in token where scalar.properties.generalCategory == .otherLetter {
                    letters += 1
                    let code = scalar.value
                    counts[code, default: Count()].occurrences += 1
                    if seen.insert(code).inserted { counts[code]!.words += 1 }
                }
            }
            for (code, value) in counts {
                var count = value
                count.ayat = 1
                table[code, default: Form(id: code)].total.add(count)
                table[code]!.surahs[surah, default: Count()].add(count)
                table[code]!.entries.append(Entry(id: gid, count: count))
            }
        }
        forms = table.values.sorted { $0.id < $1.id }
        wordStarts.append(words + 1)
        letterStarts.append(letters + 1)
        firstWord = wordStarts
        firstLetter = letterStarts
        wordCount = words
        letterCount = letters
    }
}

#if os(iOS)
import SwiftUI

private actor LetterLoader {
    static let shared = LetterLoader()
    private var catalog: LetterCatalog?

    func load() -> LetterCatalog? {
        if catalog == nil, let corpus = WarshText.bundled {
            catalog = LetterCatalog(corpus: corpus)
        }
        return catalog
    }
}

struct LetterExplorer: View {
    @State private var catalog: LetterCatalog?
    @State private var loaded = false
    @State private var frequentFirst = false

    var body: some View {
        List {
            if let catalog {
                Section {
                    LabeledContent("Written letters", value: catalog.letterCount.formatted())
                    LabeledContent("Words", value: catalog.wordCount.formatted())
                    NavigationLink("Find by letter or word number") { EditionLocator(catalog: catalog) }
                    Picker("Order", selection: $frequentFirst) {
                        Text("Letter").tag(false)
                        Text("Frequency").tag(true)
                    }.pickerStyle(.segmented)
                } footer: {
                    Text("Counts written base letters in the Moroccan Warsh text. Hamza forms stay distinct. Shadda, dagger alif and other marks are preserved separately.")
                }
                Section("Letter forms · " + String(catalog.forms.count)) {
                    let forms = frequentFirst ? catalog.forms.sorted { $0.total.occurrences > $1.total.occurrences } : catalog.forms
                    ForEach(forms) { form in
                        NavigationLink {
                            LetterOccurrences(form: form)
                        } label: {
                            HStack {
                                Text(verbatim: form.glyph)
                                    .font(.custom("ScheherazadeNew-Regular", size: 36, relativeTo: .title))
                                    .frame(minWidth: 46)
                                Text(String(format: "U+%04X", form.id))
                                    .font(.caption.monospaced()).foregroundStyle(.secondary)
                                Spacer()
                                Text(form.total.occurrences.formatted()).monospacedDigit()
                            }
                        }
                    }
                }
            } else if loaded {
                Text("The bundled text could not be opened.")
            } else {
                ProgressView("Counting letters offline…")
            }
        }
        .navigationTitle("Letter explorer")
        .task {
            catalog = await LetterLoader.shared.load()
            loaded = true
        }
    }
}

private struct EditionLocator: View {
    let catalog: LetterCatalog
    @State private var byLetter = true
    @State private var input = "1"

    private var address: LetterCatalog.Address? {
        guard !input.isEmpty, input.count <= 7,
              input.allSatisfy({ $0.wholeNumberValue != nil }),
              let n = Int(input.compactMap { $0.wholeNumberValue }.map(String.init).joined()) else { return nil }
        return byLetter ? catalog.locate(letter: n) : catalog.locate(word: n)
    }

    var body: some View {
        Form {
            Section {
                Picker("Find by", selection: $byLetter) {
                    Text("Letter").tag(true)
                    Text("Word").tag(false)
                }.pickerStyle(.segmented)
                TextField("Number from the beginning", text: $input).keyboardType(.numberPad)
            } footer: {
                Text("Count from 1 to \(byLetter ? catalog.letterCount : catalog.wordCount) in this Moroccan Warsh edition. Marks and additional headings have no separate number.")
            }
            if let a = address, let corpus = WarshText.bundled {
                let line = corpus.text(at: a.gid)
                let word = LetterCatalog.breakdown(line)[a.wordInAyah-1]
                Section(Passage.reference(a.gid)) {
                    Text(verbatim: line)
                        .font(.custom("ScheherazadeNew-Regular", size: 26, relativeTo: .body))
                        .frame(maxWidth: .infinity, alignment: .trailing)
                    LabeledContent("Word \(a.word)") { Text(verbatim: word.text).font(.title2) }
                    if byLetter {
                        LabeledContent("Letter \(a.letter)") {
                            Text(verbatim: word.units[a.letterInWord-1]).font(.title)
                        }
                        LabeledContent("Position in word", value: String(a.letterInWord))
                    }
                    NavigationLink("See every word and mark") { AyahLetters(gid: a.gid) }
                }
                Section("Position") {
                    LabeledContent("In ayah", value: String(byLetter ? a.letterInAyah : a.wordInAyah))
                    LabeledContent("In surah", value: String(byLetter ? a.letterInSurah : a.wordInSurah))
                    LabeledContent("Ayah in Quran", value: String(a.gid))
                    LabeledContent("Page", value: String(MuhammadiPages.page(containing: a.gid)))
                    NavigationLink("Open in reader") { QuranReader(surah: Passage.surah(a.gid), start: a.gid) }
                }
            } else { Text("Enter a number within this edition’s range.") }
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("Find by number")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct LetterOccurrences: View {
    let form: LetterCatalog.Form
    @State private var selected: Int?

    var body: some View {
        let counts = selected.flatMap { form.surahs[$0] } ?? form.total
        let entries = selected.map { surah in
            let range = WarshText.range(for: surah)
            return form.entries.filter { range.contains($0.id) }
        } ?? form.entries
        List {
            Section {
                Picker("Show", selection: $selected) {
                    Text("All surahs").tag(nil as Int?)
                    ForEach(form.surahs.keys.sorted(), id: \.self) { surah in
                        Text("\(MushafIndex.names[surah]) · \(form.surahs[surah]?.occurrences ?? 0)")
                            .tag(Optional(surah))
                    }
                }
                LabeledContent("Occurrences", value: counts.occurrences.formatted())
                LabeledContent("Words containing it", value: counts.words.formatted())
                LabeledContent("Ayat containing it", value: counts.ayat.formatted())
            }
            Section("Occurrences by ayah") {
                ForEach(entries) { entry in
                    NavigationLink {
                        AyahLetters(gid: entry.id, selected: form.id)
                    } label: {
                        LabeledContent(Passage.reference(entry.id), value: entry.count.occurrences.formatted())
                    }
                }
            }
        }
        .navigationTitle("Letter · " + form.glyph)
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct AyahLetters: View {
    let gid: Int
    var selected: UInt32? = nil

    var body: some View {
        List {
            if let corpus = WarshText.bundled {
                let text = corpus.text(at: gid)
                let words = LetterCatalog.breakdown(text)
                Section {
                    Text(verbatim: text)
                        .font(.custom("ScheherazadeNew-Regular", size: 26, relativeTo: .body))
                        .frame(maxWidth: .infinity, alignment: .trailing)
                    NavigationLink("Open in reader") {
                        QuranReader(surah: Passage.surah(gid), start: gid)
                    }
                } footer: {
                    Text("Expand a word to see each base letter with its following signs in source order.")
                }
                Section("\(words.count) words · \(words.reduce(0) { $0 + $1.units.count }) letters") {
                    ForEach(words) { word in
                        DisclosureGroup {
                            ForEach(word.units.indices, id: \.self) { i in
                                let unit = word.units[i]
                                HStack {
                                    Text(String(i + 1)).foregroundStyle(.secondary)
                                    Text(unit.unicodeScalars.map { String(format: "U+%04X", $0.value) }.joined(separator: " "))
                                        .font(.caption.monospaced()).textSelection(.enabled)
                                    Spacer()
                                    Text(verbatim: unit)
                                        .font(.custom("ScheherazadeNew-Regular", size: 30, relativeTo: .title))
                                }
                                .listRowBackground(selected != nil && unit.unicodeScalars.first?.value == selected ? Color.yellow.opacity(0.25) : Color.clear)
                            }
                        } label: {
                            HStack {
                                Text(String(word.id)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                                if let selected {
                                    let n = word.units.filter { $0.unicodeScalars.first?.value == selected }.count
                                    if n > 0 { Text("×\(n)").font(.headline).foregroundStyle(.tint) }
                                }
                                Spacer()
                                Text(verbatim: word.text)
                                    .font(.custom("ScheherazadeNew-Regular", size: 28, relativeTo: .body))
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle(Passage.reference(gid))
        .navigationBarTitleDisplayMode(.inline)
    }
}
#endif
