import Foundation

/// Moroccan Muhammadi dataset v1.0.0 (CC BY 4.0). Source and attribution in README.
struct WarshText {
    private let lines: [String]
    static let bundled = Bundle.main.url(forResource: "Warsh", withExtension: "txt")
        .flatMap { try? String(contentsOf: $0, encoding: .utf8) }
        .flatMap { WarshText(source: $0) }

    init?(source: String) {
        // Retain empty rows so a missing verse can never silently shift all later ones.
        var verses = source.components(separatedBy: "\n")
        if verses.last == "" { verses.removeLast() }
        guard verses.count == 6214 else { return nil }
        for index in MushafIndex.surahs.indices {
            for id in Self.range(for: index) {
                let number = id - MushafIndex.surahs[index] + 1
                guard verses[id - 1].hasSuffix("﴿\(number)﴾") else { return nil }
            }
        }
        for id in MushafIndex.splitStarts {
            let line = verses[Passage(id: id).first - 1]
            guard let mark = line.firstIndex(of: "۞"), mark != line.startIndex else { return nil }
        }
        lines = verses
    }

    // Surah indices are zero-based. Al-Fatiha already carries this opening
    // in the source, and At-Tawba has no opening formula.
    func opening(for surah: Int) -> String? {
        guard surah != 0, surah != 8 else { return nil }
        return lines[0].split(separator: " ").prefix(4).joined(separator: " ")
    }

    static func range(for surah: Int) -> ClosedRange<Int> {
        let next = surah + 1
        let end = next < MushafIndex.surahs.count ? MushafIndex.surahs[next] - 1 : 6214
        return MushafIndex.surahs[surah]...end
    }

    func text(at id: Int, within passage: Passage? = nil) -> String {
        let full = lines[id - 1]
        guard let p = passage else { return full }
        if id == p.first && p.startsMidAyah, let mark = full.firstIndex(of: "۞") {
            return String(full[mark...])
        }
        if id == p.last && p.endsMidAyah, let mark = full.firstIndex(of: "۞") {
            return String(full[..<mark])
        }
        return full
    }

    static func cue(for text: String) -> String {
        let words = text.split(whereSeparator: { $0.isWhitespace || $0 == "۞" })
        return words.first.map(String.init) ?? ""
    }

    private static func nameKey(_ input: String) -> String {
        let folded = input.folding(options: [.diacriticInsensitive, .caseInsensitive],
                                   locale: Locale(identifier: "ar"))
        return folded.compactMap { character -> String? in
            if let digit = character.wholeNumberValue { return String(digit) }
            return character.isLetter ? String(character) : nil
        }.joined()
    }

    private static let names = MushafIndex.names.map(nameKey)
    private static let arabic = MushafIndex.arabic.map(nameKey)

    static func matchingSurahs(_ query: String) -> [Int] {
        if query.isEmpty { return Array(names.indices) }
        guard !query.contains(":") else { return [] }
        let search = nameKey(query)
        guard !search.isEmpty else { return [] }
        return names.indices.filter { index in
            String(index + 1) == search || names[index].contains(search) || arabic[index].contains(search)
        }
    }
}

/// Token IDs and postings only. Display text always comes from WarshText.
struct WarshIndex {
    private var dictionary = [String: Int]()
    private var aliases = [String: Set<Int>]()
    private var rows = [[Int]]()
    private var postings = [[Int]]()

    private static func fold(_ raw: String) -> String {
        RecitationTracker.normalize(raw).replacingOccurrences(of: "ءا", with: "ا")
    }

    init(_ corpus: WarshText) {
        rows.reserveCapacity(6214)
        for id in 1...6214 {
            var row = [Int]()
            for word in corpus.text(at: id).split(whereSeparator: { $0.isWhitespace || $0.isPunctuation }) {
                let raw = String(word)
                let key = Self.fold(raw)
                guard !key.isEmpty else { continue }
                let token = dictionary[key] ?? postings.count
                if token == postings.count {
                    dictionary[key] = token
                    postings.append([])
                }
                // A typed full alif may correspond to a dagger alif in the mushaf.
                if raw.unicodeScalars.contains("\u{0670}") {
                    let expanded = Self.fold(raw.replacingOccurrences(of: "\u{0670}", with: "ا",
                                                                                      options: .literal))
                    if expanded != key { aliases[expanded, default: []].insert(token) }
                }
                if postings[token].last != id { postings[token].append(id) }
                row.append(token)
            }
            rows.append(row)
        }
    }

    static func reference(_ query: String) -> Int? {
        let parts = query.split(separator: ":", omittingEmptySubsequences: false)
        func number(_ piece: Substring) -> Int? {
            let digits = piece.trimmingCharacters(in: .whitespaces)
            guard (1...3).contains(digits.count), digits.allSatisfy({ $0.isNumber }) else { return nil }
            return Int(digits.compactMap(\.wholeNumberValue).map(String.init).joined())
        }
        guard parts.count == 2, let surah = number(parts[0]), (1...114).contains(surah),
              let ayah = number(parts[1]) else { return nil }
        let range = WarshText.range(for: surah - 1)
        guard (1...range.count).contains(ayah) else { return nil }
        return range.lowerBound + ayah - 1
    }

    func search(_ text: String) -> [Int] {
        if text.contains(":") { return Self.reference(text).map { [$0] } ?? [] }
        var terms = [Set<Int>]()
        for part in text.split(whereSeparator: { $0.isWhitespace || $0.isPunctuation }) {
            let key = Self.fold(String(part))
            guard !key.isEmpty else {
                if part.contains(where: { $0.isLetter }) { return [] }
                continue
            }
            var tokens = aliases[key] ?? []
            if let token = dictionary[key] { tokens.insert(token) }
            guard !tokens.isEmpty else { return [] }
            terms.append(tokens)
        }
        // Start from the least frequent term, then verify order within each ayah.
        func cost(_ term: Set<Int>) -> Int { term.reduce(0) { $0 + postings[$1].count } }
        guard let rare = terms.min(by: { cost($0) < cost($1) }) else { return [] }
        if terms.count == 1, let first = rare.first, rare.count == 1 { return postings[first] }
        return Set(rare.flatMap { postings[$0] }).sorted().filter { id in
            let row = rows[id - 1]
            guard row.count >= terms.count else { return false }
            return (0...(row.count - terms.count)).contains { start in
                terms.indices.allSatisfy { terms[$0].contains(row[start + $0]) }
            }
        }
    }

    /// Rank by longest shared consecutive run, with stable Quran order for ties.
    func related(to id: Int) -> [Int] {
        guard id > 0, rows.indices.contains(id - 1) else { return [] }
        let source = rows[id - 1]
        guard source.count >= 3 else { return [] }
        var scores = [Int: Int]()
        for i in 0...(source.count - 3) {
            let anchor = (i...i+2).min { postings[source[$0]].count < postings[source[$1]].count }!
            for other in postings[source[anchor]] where other != id {
                let row = rows[other - 1]
                for j in row.indices where row[j] == source[i] {
                    var length = 1
                    while i + length < source.count && j + length < row.count &&
                            source[i + length] == row[j + length] { length += 1 }
                    if length >= 3 { scores[other] = max(length, scores[other] ?? 0) }
                }
            }
        }
        return scores.keys.sorted { (-(scores[$0]!), $0) < (-(scores[$1]!), $1) }
    }
}

/// Build once, off the main actor and only when the reader asks for it.
actor WarshLookup {
    static let shared = WarshLookup()
    private var cached: WarshIndex?

    func results(for query: String, relatedTo id: Int? = nil) -> [Int] {
        guard !Task.isCancelled else { return [] }
        if query.contains(":") { return WarshIndex.reference(query).map { [$0] } ?? [] }
        if cached == nil, let corpus = WarshText.bundled { cached = WarshIndex(corpus) }
        guard !Task.isCancelled, let cached else { return [] }
        if let id { return cached.related(to: id) }
        return cached.search(query)
    }
}
