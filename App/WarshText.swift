import Foundation
import CryptoKit

/// Moroccan Muhammadi dataset v1.0.0 (CC BY 4.0). Source and attribution in README.
struct WarshText {
    private let lines: [String]
    static let bundled = Bundle.main.url(forResource: "Warsh", withExtension: "txt")
        .flatMap { try? Data(contentsOf: $0) }.flatMap(verified)

    static func verified(_ bytes: Data) -> WarshText? {
        let digest = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
        guard digest == "5bb6abce9405303381503d469e0acb34a0ca9ff80789799d21adc51972d877f3",
              let text = String(data: bytes, encoding: .utf8) else { return nil }
        return WarshText(source: text)
    }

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

enum MatchPosition: String, CaseIterable {
    case whole = "Whole ayah"
    case opening = "Beginning"
    case ending = "Ending"
    case anywhere = "Anywhere"

    func accepts(_ span: Range<Int>, count: Int) -> Bool {
        switch self {
        case .whole: return span.count == count
        case .opening: return span.lowerBound == 0
        case .ending: return span.upperBound == count
        case .anywhere: return true
        }
    }
}

struct RepeatGroup: Identifiable {
    let hits: [VerseHit]
    let total: Int
    var id: Int { hits[0].id * 1000 + hits[0].spans[0].lowerBound }

    var surahs: Set<Int> { Set(hits.map { Passage.surah($0.id) }) }

    func includes(surah: Int?, acrossSurahs: Bool) -> Bool {
        if !acrossSurahs && surah == nil { return true }
        let places = surahs
        return (!acrossSurahs || places.count > 1) && (surah.map { places.contains($0) } ?? true)
    }

    func phrase(in corpus: WarshText) -> String {
        let first = hits[0]
        let words = WarshIndex.words(corpus.text(at: first.id))
        return words[first.spans[0]].joined(separator: " ")
    }
}

struct CrossingHit: Hashable {
    let first: Int
    let start: Int
    let last: Int
    let stop: Int
}

struct VerseHit: Identifiable {
    let id: Int
    let spans: [Range<Int>]
}

// A match count includes every starting position, even inside a single ayah.
struct Concordance {
    let hits: [VerseHit]
    let counts: [Int: Int]
    let total: Int

    init(_ hits: [VerseHit] = []) {
        self.hits = hits
        var counts = [Int: Int]()
        for hit in hits {
            counts[Passage.surah(hit.id), default: 0] += hit.spans.count
        }
        self.counts = counts
        total = counts.values.reduce(0, +)
    }
}

/// Token IDs and postings only. Display text always comes from WarshText.
struct WarshIndex {
    private let corpus: WarshText
    private var spellingIDs = [String: Int]()
    private var dictionary = [String: Int]()
    private var aliases = [String: Set<Int>]()
    private var rows = [[Int]]()
    private var exactRows = [[Int]]()
    private var postings = [[Int]]()

    private static func fold(_ raw: String) -> String {
        RecitationTracker.normalize(raw).replacingOccurrences(of: "ءا", with: "ا")
    }

    static func words(_ text: String) -> [Substring] {
        text.split(whereSeparator: { $0.isWhitespace || $0.isPunctuation })
            .filter { !fold(String($0)).isEmpty }
    }

    // Preserve letter distinctions including hamza, ta marbuta and alif maqsura.
    private static func letters(_ word: Substring) -> String {
        String(String.UnicodeScalarView(word.unicodeScalars.filter {
            switch $0.value {
            case 0x621...0x63A, 0x641...0x64A, 0x671, 0x6CC, 0x6D2: return true
            default: return false
            }
        }))
    }

    init(_ corpus: WarshText) {
        self.corpus = corpus
        rows.reserveCapacity(6214)
        exactRows.reserveCapacity(6214)
        for id in 1...6214 {
            var row = [Int]()
            var exact = [Int]()
            for word in corpus.text(at: id).split(whereSeparator: { $0.isWhitespace || $0.isPunctuation }) {
                let raw = String(word)
                let key = Self.fold(raw)
                guard !key.isEmpty else { continue }
                let spelling = Self.letters(word)
                let spellingID = spellingIDs[spelling] ?? spellingIDs.count
                spellingIDs[spelling] = spellingID
                exact.append(spellingID)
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
            exactRows.append(exact)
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
        occurrences(text).map(\.id)
    }

    // Count overlapping fragments per spelling once, then expand to word positions.
    // One span per occurrence keeps the location totals exact even if they coincide.
    func fragments(_ query: String) -> [VerseHit] {
        let parts = Self.words(query)
        guard parts.count == 1, !query.contains(":") else { return [] }
        let needle = Array(Self.letters(parts[0]).unicodeScalars)
        guard !needle.isEmpty else { return [] }
        var frequencies = Array(repeating: 0, count: spellingIDs.count)
        for (key, token) in spellingIDs {
            let letters = Array(key.unicodeScalars)
            guard letters.count >= needle.count else { continue }
            for start in 0...(letters.count - needle.count) {
                if needle.indices.allSatisfy({ letters[start + $0] == needle[$0] }) {
                    frequencies[token] += 1
                }
            }
        }
        return exactRows.enumerated().compactMap { i, row in
            var spans = [Range<Int>]()
            for j in row.indices {
                for _ in 0..<frequencies[row[j]] { spans.append(j..<(j+1)) }
            }
            return spans.isEmpty ? nil : VerseHit(id: i + 1, spans: spans)
        }
    }

    private func queryTerms(_ text: String) -> [Set<Int>] {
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
        return terms
    }

    // Only starts close enough to cross the first boundary can match.
    func crossing(_ text: String, sameLetters: Bool) -> [CrossingHit] {
        let terms = queryTerms(text)
        guard terms.count > 1, !text.contains(":") else { return [] }
        let spelling = sameLetters ? Self.words(text).map { spellingIDs[Self.letters($0)] } : []
        if sameLetters && (spelling.count != terms.count || spelling.contains(nil)) { return [] }
        var hits = [CrossingHit]()
        for id in Set(terms[0].flatMap { postings[$0] }).sorted() {
            let end = WarshText.range(for: Passage.surah(id)).upperBound
            guard id < end else { continue }
            let length = rows[id - 1].count
            for start in max(0, length - terms.count + 1)..<length {
                var verse = id, word = start
                for k in terms.indices {
                    if word == rows[verse - 1].count {
                        if verse == end { break }
                        verse += 1
                        word = 0
                    }
                    guard terms[k].contains(rows[verse - 1][word]),
                          !sameLetters || spelling[k] == exactRows[verse - 1][word] else { break }
                    if k == terms.count - 1 {
                        hits.append(CrossingHit(first: id, start: start, last: verse, stop: word + 1))
                    }
                    word += 1
                }
            }
        }
        return hits
    }

    func occurrences(_ text: String, sameLetters: Bool = false, position: MatchPosition = .anywhere) -> [VerseHit] {
        if text.contains(":") { return Self.reference(text).map { [VerseHit(id: $0, spans: [])] } ?? [] }
        let spelling = sameLetters ? Self.words(text).map(Self.letters) : []
        let terms = queryTerms(text)
        // Start from the least frequent term, then verify order within each ayah.
        func cost(_ term: Set<Int>) -> Int { term.reduce(0) { $0 + postings[$1].count } }
        guard let rare = terms.min(by: { cost($0) < cost($1) }) else { return [] }
        let candidates = rare.count == 1 ? postings[rare.first!] : Set(rare.flatMap { postings[$0] }).sorted()
        return candidates.compactMap { id -> VerseHit? in
            let row = rows[id - 1]
            guard row.count >= terms.count else { return nil }
            let original = sameLetters ? Self.words(corpus.text(at: id)) : []
            var spans = [Range<Int>]()
            for start in 0...(row.count - terms.count) {
                let range = start..<(start + terms.count)
                guard position.accepts(range, count: row.count) else { continue }
                guard terms.indices.allSatisfy({ terms[$0].contains(row[start + $0]) }) else { continue }
                if sameLetters && original[range].map(Self.letters) != spelling { continue }
                spans.append(range)
            }
            return spans.isEmpty ? nil : VerseHit(id: id, spans: spans)
        }
    }

    // Group equal slices, retaining every occurrence but requiring two distinct ayat.
    // A source filter limits the keys we index to phrases present in that ayah.
    func groups(_ position: MatchPosition, length: Int, source: Int? = nil) -> [RepeatGroup] {
        guard length > 0 else { return [] }
        func starts(_ row: [Int]) -> Range<Int> {
            if position == .whole { return 0..<1 }
            guard row.count >= length else { return 0..<0 }
            let last = row.count - length
            switch position {
            case .opening: return 0..<1
            case .ending: return last..<(last + 1)
            default: return 0..<(last + 1)
            }
        }
        var buckets = [ArraySlice<Int>: [VerseHit]]()
        if let source {
            guard (1...exactRows.count).contains(source) else { return [] }
            let row = exactRows[source - 1]
            for start in starts(row) {
                let width = position == .whole ? row.count : length
                buckets[row[start..<(start + width)]] = []
            }
            if buckets.isEmpty { return [] }
        }
        for (offset, row) in exactRows.enumerated() {
            if Task.isCancelled { return [] }
            let width = position == .whole ? row.count : length
            for start in starts(row) {
                let span = start..<(start + width)
                let key = row[span]
                if source != nil && buckets[key] == nil { continue }
                let id = offset + 1
                if buckets[key]?.last?.id == id {
                    let previous = buckets[key]!.removeLast()
                    buckets[key]!.append(VerseHit(id: id, spans: previous.spans + [span]))
                } else {
                    buckets[key, default: []].append(VerseHit(id: id, spans: [span]))
                }
            }
        }
        let groups = buckets.values.compactMap { hits -> RepeatGroup? in
            guard hits.count > 1 else { return nil }
            let total = hits.reduce(0) { $0 + $1.spans.count }
            return RepeatGroup(hits: hits, total: total)
        }
        return groups.sorted { lhs, rhs in
            lhs.hits.count == rhs.hits.count ? lhs.id < rhs.id : lhs.hits.count > rhs.hits.count
        }
    }

    /// Rank by longest shared consecutive run, with stable Quran order for ties.
    // LCS via increasing source positions. Visit repeated positions backwards
    // so a single word in the candidate can never be counted twice.
    func orderedCounts(_ id: Int) -> [Int] {
        guard id > 0, exactRows.indices.contains(id - 1) else { return [] }
        var positions = [Int: [Int]]()
        for k in exactRows[id - 1].indices.reversed() {
            positions[exactRows[id - 1][k], default: []].append(k)
        }
        var tails = [Int]()
        return exactRows.map { row in
            tails.removeAll(keepingCapacity: true)
            for word in row {
                guard let offsets = positions[word] else { continue }
                for offset in offsets {
                    var lo = 0, hi = tails.count
                    while lo < hi {
                        let mid = (lo + hi) / 2
                        if tails[mid] < offset { lo = mid + 1 } else { hi = mid }
                    }
                    if lo == tails.count { tails.append(offset) } else { tails[lo] = offset }
                }
            }
            return tails.count
        }
    }

    func orderedMatches(_ id: Int, minimum: Int) -> [VerseHit] {
        let counts = orderedCounts(id)
        guard !counts.isEmpty else { return [] }
        let a = exactRows[id - 1]
        let candidates = counts.indices.filter { $0 != id - 1 && counts[$0] >= max(1, minimum) }
        return candidates.sorted { i, j in
            // Compare 2 * LCS / total words without rounding.
            let left = counts[i] * (a.count + exactRows[j].count)
            let right = counts[j] * (a.count + exactRows[i].count)
            if left != right { return left > right }
            if counts[i] != counts[j] { return counts[i] > counts[j] }
            return i < j
        }.map { i in
            let b = exactRows[i]
            var start = 0
            var spans = [Range<Int>]()
            for gap in WordingGap.find(a, b) {
                if start < gap.right.lowerBound { spans.append(start..<gap.right.lowerBound) }
                start = gap.right.upperBound
            }
            if start < b.count { spans.append(start..<b.count) }
            return VerseHit(id: i + 1, spans: spans)
        }
    }

    func related(to id: Int) -> [Int] { sharedRuns(to: id).map(\.id) }

    func sharedRuns(to id: Int) -> [VerseHit] {
        guard id > 0, rows.indices.contains(id - 1) else { return [] }
        let source = rows[id - 1]
        guard source.count >= 3 else { return [] }
        var scores = [Int: Range<Int>]()
        for i in 0...(source.count - 3) {
            let anchor = (i...i+2).min { postings[source[$0]].count < postings[source[$1]].count }!
            for other in postings[source[anchor]] where other != id {
                let row = rows[other - 1]
                for j in row.indices where row[j] == source[i] {
                    var length = 1
                    while i + length < source.count && j + length < row.count &&
                            source[i + length] == row[j + length] { length += 1 }
                    if length >= 3, length > (scores[other]?.count ?? 0) {
                        scores[other] = j..<(j + length)
                    }
                }
            }
        }
        return scores.map { VerseHit(id: $0.key, spans: [$0.value]) }.sorted {
            (-$0.spans[0].count, $0.id) < (-$1.spans[0].count, $1.id)
        }
    }
}

/// Build once, off the main actor and only when the reader asks for it.
actor WarshLookup {
    static let shared = WarshLookup()
    private var cached: WarshIndex?

    private func index() -> WarshIndex? {
        guard !Task.isCancelled else { return nil }
        if cached == nil, let corpus = WarshText.bundled { cached = WarshIndex(corpus) }
        return Task.isCancelled ? nil : cached
    }

    func results(for query: String, sameLetters: Bool, position: MatchPosition) -> Concordance {
        if query.contains(":") {
            return Concordance(WarshIndex.reference(query).map { [VerseHit(id: $0, spans: [])] } ?? [])
        }
        return Concordance(index()?.occurrences(query, sameLetters: sameLetters, position: position) ?? [])
    }

    func groups(_ position: MatchPosition, length: Int, source: Int?) -> [RepeatGroup] {
        index()?.groups(position, length: length, source: source) ?? []
    }

    func filteredGroups(_ position: MatchPosition, length: Int, source: Int?, surah: Int?, across: Bool) -> [RepeatGroup] {
        groups(position, length: length, source: source).filter {
            !Task.isCancelled && $0.includes(surah: surah, acrossSurahs: across)
        }
    }

    func connections(from surah: Int, position: MatchPosition, length: Int) -> [SurahBridge] {
        index()?.connections(from: surah, position: position, length: length) ?? []
    }

    func fragments(_ query: String) -> Concordance {
        Concordance(index()?.fragments(query) ?? [])
    }

    func crossing(_ query: String, sameLetters: Bool) -> [CrossingHit] {
        index()?.crossing(query, sameLetters: sameLetters) ?? []
    }

    func ordered(_ id: Int, minimum: Int) -> [VerseHit] {
        index()?.orderedMatches(id, minimum: minimum) ?? []
    }

    func related(to id: Int) -> [VerseHit] { index()?.sharedRuns(to: id) ?? [] }
}

/// Location of the first word of a match. The other side of a split ayah
/// remains visible in the reader without counting a crossing phrase twice.
enum MatchArea: String, CaseIterable {
    case surah = "Surah"
    case juz = "Juz"
    case hizb = "Hizb"
    case thumn = "Thumn"
    case page = "Page"

    func label(_ number: Int) -> String {
        if self == .surah { return MushafIndex.names[number] }
        return "\(rawValue) \(number)"
    }

    private static let pages: [Int] = {
        var map = Array(repeating: 0, count: 6215)
        for number in MuhammadiPages.numbers {
            for id in MuhammadiPages.verses(number) { map[id] = number }
        }
        return map
    }()

    private static let passages: [Int] = {
        var map = Array(repeating: 0, count: 6215)
        for p in Passage.all {
            for id in p.first...p.last { map[id] = p.id }
        }
        return map
    }()

    func groups(_ result: Concordance, corpus: WarshText) -> [Int: [VerseHit]] {
        var buckets = [Int: [VerseHit]]()
        for hit in result.hits {
            switch self {
            case .surah: buckets[Passage.surah(hit.id), default: []].append(hit)
            case .page: buckets[Self.pages[hit.id], default: []].append(hit)
            default:
                let passage = Passage(id: Self.passages[hit.id])
                func section(_ p: Passage) -> Int {
                    switch self {
                    case .juz: return p.juz
                    case .hizb: return p.hizb
                    default: return p.id
                    }
                }
                let current = section(passage)
                if passage.startsMidAyah && passage.first == hit.id {
                    let previous = Passage(id: passage.id-1)
                    let earlier = section(previous)
                    if earlier != current {
                        let split = WarshIndex.words(corpus.text(at: hit.id, within: previous)).count
                        let left = hit.spans.filter { $0.lowerBound < split }
                        let right = hit.spans.filter { $0.lowerBound >= split }
                        if !left.isEmpty { buckets[earlier, default: []].append(VerseHit(id: hit.id, spans: left)) }
                        if !right.isEmpty { buckets[current, default: []].append(VerseHit(id: hit.id, spans: right)) }
                        continue
                    }
                }
                buckets[current, default: []].append(hit)
            }
        }
        return buckets
    }
}

struct PhraseSelection {
    private(set) var first: Int?
    private(set) var span: ClosedRange<Int>?

    mutating func tap(_ number: Int) {
        if let start = first {
            span = min(start,number)...max(start,number)
            first = nil
        } else {
            first = number
            span = number...number
        }
    }

    func phrase(_ words: [String]) -> String {
        guard let span, span.lowerBound >= 0, span.upperBound < words.count else { return "" }
        return words[span].joined(separator: " ")
    }
}
