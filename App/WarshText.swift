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

    static func matchingSurahs(_ query: String) -> [Int] {
        func key(_ input: String) -> String {
            input.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "ar"))
                .filter { $0.isLetter || $0.isNumber }
        }
        let search = key(query)
        return MushafIndex.names.indices.filter { index in
            search.isEmpty || String(index + 1) == search ||
            key(MushafIndex.names[index]).contains(search) ||
            key(MushafIndex.arabic[index]).contains(search)
        }
    }
}
