import Foundation

/// Match a short rolling transcript against a fixed passage. The recognizer
/// never supplies display text. Every visible word comes from the Warsh index.
struct RecitationTracker {
    struct Word {
        let verse: Int
        let text: String
        let key: String
    }

    let words: [Word]
    let ranges: [Int: Range<Int>]
    private(set) var cursor = 0 // first word still hidden
    private(set) var checks = Set<Int>()
    private var pendingGap = 0
    private var previous: [String] = []

    init(corpus: WarshText, passage: Passage, start: Int) {
        var words = [Word]()
        var ranges = [Int: Range<Int>]()
        for id in passage.first...passage.last {
            let begin = words.count
            let line = corpus.text(at: id, within: passage)
            var prefix = ""
            for part in line.split(whereSeparator: \.isWhitespace) {
                let key = Self.normalize(String(part))
                if key.isEmpty {
                    if words.count > begin {
                        let last = words.removeLast()
                        words.append(Word(verse: id, text: last.text + " " + part, key: last.key))
                    } else { prefix += part + " " }
                } else {
                    words.append(Word(verse: id, text: prefix + part, key: key))
                    prefix = ""
                }
            }
            ranges[id] = begin..<words.count
        }
        self.words = words
        self.ranges = ranges
        cursor = ranges[start]?.lowerBound ?? 0
    }

    static func normalize(_ text: String) -> String {
        var result = ""
        for scalar in text.unicodeScalars {
            switch scalar.value {
            case 0x622, 0x623, 0x625, 0x671: result += "ا"
            case 0x6CC, 0x6D2, 0x649, 0x626: result += "ي"
            case 0x624: result += "و"
            case 0x629: result += "ه"
            case 0x621...0x63A, 0x641...0x64A: result.unicodeScalars.append(scalar)
            default: break
            }
        }
        return result
    }

    mutating func jump(to verse: Int) {
        guard let range = ranges[verse] else { return }
        cursor = range.lowerBound
        previous = []
        pendingGap = 0
    }

    mutating func hint() {
        guard cursor < words.count else { return }
        pendingGap = 0
        checks.insert(cursor)
        cursor += 1
    }

    // Keep the longest local chain of matches, allowing an extra spoken word
    // (e.g. a restart). Never infer progress from elapsed time or loudness.
    mutating func hear(_ transcript: String) {
        let heard = transcript.split(whereSeparator: \.isWhitespace)
            .map { Self.normalize(String($0)) }.filter { !$0.isEmpty }
        guard cursor < words.count, !heard.isEmpty, heard != previous || pendingGap > 0 else { return }
        previous = heard
        let left = max(0, cursor - 16)
        let right = min(words.count, cursor + 12)
        var best = 0
        var end = cursor
        var gap = 0
        for start in left..<min(cursor + 3, right) {
            let skipped = max(0, start - cursor)
            for i in heard.indices where heard[i] == words[start].key {
                var j = i
                var k = start
                var score = 0
                while k < right && j < heard.count {
                    if heard[j] == words[k].key {
                        score += 4
                        k += 1
                        j += 1
                    } else if j + 1 < heard.count, heard[j + 1] == words[k].key {
                        score -= 1
                        j += 1
                    } else { break }
                }
                // A pair of consecutive matches can re-anchor after an
                // uncertain word. Save the gap for review, never auto-grade.
                if skipped > 0 && (k - start < 2 || score < 8) { continue }
                guard k > cursor, j >= heard.count - 2 else { continue }
                if k - start == 1 && start == cursor {
                    // Stale words on the left of a sliding window are not new speech.
                    if j < heard.count - 1 { continue }
                    if i > 0 && cursor > 0 && heard[i - 1] != words[cursor - 1].key
                        && words[left..<cursor].contains(where: { $0.key == heard[i] }) { continue }
                }
                score -= skipped + (heard.count - j)
                if score > best {
                    best = score
                    end = k
                    gap = skipped
                }
            }
        }
        // Partial CTC results frequently revise the last few words. Require
        // the same missing span in two observations before moving past it.
        if gap > 0 && pendingGap != gap {
            pendingGap = gap
            return
        }
        pendingGap = 0
        checks.formUnion(cursor..<(cursor + gap))
        cursor = end
    }
}
