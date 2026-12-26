import Foundation

/// Writer-owned rolling PCM. Keep tap chunks intact so trimming old audio
/// never moves several seconds of samples on the recording queue.
struct RecentAudio {
    private var chunks = [[Float]]()
    private(set) var count = 0

    mutating func append(_ chunk: [Float], capacity: Int) {
        guard !chunk.isEmpty else { return }
        chunks.append(chunk)
        count += chunk.count
        while let first = chunks.first, count - first.count >= capacity {
            count -= first.count
            chunks.removeFirst()
        }
    }

    func latest(_ requested: Int) -> [Float] {
        let length = min(count, requested)
        var output = [Float]()
        output.reserveCapacity(length)
        var skip = count - length
        for chunk in chunks {
            if skip >= chunk.count {
                skip -= chunk.count
            } else {
                output.append(contentsOf: chunk.dropFirst(skip))
                skip = 0
            }
        }
        return output
    }
}


/// Keep the short, responsive window while words are arriving. If the
/// tracker stalls, try longer windows in pairs so the second result can
/// corroborate a gap in the first without switching context in between.
struct RecitationWindow {
    static let maximumSeconds = 6
    private static let retryAfter = 5
    private var misses = 0

    func frames(rate: Int) -> Int {
        let retry = misses - Self.retryAfter
        if retry >= 0 && retry % 4 < 2 { return rate * Self.maximumSeconds }
        return rate * 36 / 10
    }

    mutating func observe(advanced: Bool) {
        misses = advanced ? 0 : misses + 1
    }
}

/// Quran ASR Tiny emits one token per Arabic letter or space. Keep the time
/// of each word's last token on the microphone clock, across overlapping windows.
struct RecitationResult {
    let keys: [String]
    let ends: [TimeInterval]

    init(_ text: String, timestamps: [Float] = [], windowStart: TimeInterval = 0) {
        let timed = timestamps.count == text.count
        var keys = [String]()
        var ends = [TimeInterval]()
        var word = ""
        for (index, character) in (text + " ").enumerated() {
            guard character.isWhitespace else {
                word.append(character)
                continue
            }
            guard !word.isEmpty else { continue }
            let key = RecitationTracker.normalize(word)
            word = ""
            guard !key.isEmpty else { continue }
            keys.append(key)
            if timed { ends.append(windowStart + Double(timestamps[index - 1])) }
        }
        self.keys = keys
        self.ends = ends
    }
}

/// Match a short rolling transcript against a fixed passage. The recognizer
/// never supplies display text. Every visible word comes from the Warsh index.
struct RecitationTracker {
    struct Word {
        let verse: Int
        let text: String
        let key: String

        // A prolonged consonant can produce two letter tokens. Only accept
        // that extra letter where the source itself carries a shadda.
        func matchesDoubledLetter(_ token: String) -> Bool {
            guard token.utf8.count == key.utf8.count + 2, key.count >= 4 else { return false }
            let scalars = text.unicodeScalars
            for i in scalars.indices where scalars[i].value == 0x651 {
                let prefix = RecitationTracker.normalize(String(scalars[..<i]))
                guard let letter = prefix.last else { continue }
                if prefix + String(letter) + key.dropFirst(prefix.count) == token { return true }
            }
            return false
        }
    }

    let words: [Word]
    let ranges: [Int: Range<Int>]
    private(set) var cursor = 0 // first word still hidden
    private(set) var checks = Set<Int>()
    private var pendingGap = 0
    private var previous: [String] = []
    private var lastEnd: TimeInterval?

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
        resetAudio()
    }

    // Capture time restarts at zero each time the microphone is opened.
    mutating func resetAudio() {
        previous = []
        pendingGap = 0
        lastEnd = nil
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
        hear(RecitationResult(transcript))
    }

    mutating func hear(_ result: RecitationResult) {
        guard cursor < words.count else { return }
        guard !result.keys.isEmpty else {
            // Silence breaks corroboration. Do not bridge a pause with a stale possible skip.
            pendingGap = 0
            return
        }
        let heard = result.keys
        if result.ends.isEmpty && pendingGap == 0 && !previous.isEmpty {
            // Fall back conservatively when token counts don't line up.
            let tail = words[..<cursor].suffix(heard.count)
            if previous.suffix(heard.count).elementsEqual(heard) ||
                tail.elementsEqual(heard, by: { $0.key == $1 }) { return }
        }
        previous = heard
        let left = max(0, cursor - 16)
        let right = min(words.count, cursor + 12)
        var best = 0
        var end = cursor
        var gap = 0
        var matchedEnd: TimeInterval?
        // A doubled consonant can only help with the expected word.
        // Require exact matches when looking for an anchor after a gap.
        func matches(_ position: Int, _ token: String) -> Bool {
            words[position].key == token ||
                (position == cursor && words[position].matchesDoubledLetter(token))
        }
        for start in left..<min(cursor + 6, right) {
            let skipped = max(0, start - cursor)
            for i in heard.indices where matches(start, heard[i]) {
                var j = i
                var k = start
                var score = 0
                while k < right && j < heard.count {
                    if matches(k, heard[j]) {
                        // Never reuse the end of the previous ayah as the
                        // beginning of the next. Token times can shift a few
                        // frames when a window slides over the same sound.
                        if k >= cursor, let lastEnd, !result.ends.isEmpty,
                           result.ends[j] <= lastEnd + 0.14 { break }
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
                if skipped > 0 {
                    // A repeated word can still be audio from BEFORE the gap.
                    // Require a stronger anchor there and after a longer loss.
                    let repeatsLast = cursor > 0 && words[start].key == words[cursor - 1].key
                    let needed = (skipped > 2 || repeatsLast) ? 3 : 2
                    guard k - start >= needed, score >= needed * 4 else { continue }
                    // Don't jump when the exact anchor was just recited.
                    if cursor - left >= needed {
                        let duplicate = (left...(cursor - needed)).contains { past in
                            (0..<needed).allSatisfy { words[past + $0].key == words[start + $0].key }
                        }
                        if duplicate { continue }
                    }
                }
                guard k > cursor, j >= heard.count - 2 else { continue }
                if k - start == 1 && start == cursor {
                    // Stale words on the left of a sliding window are not new speech.
                    if j < heard.count - 1 { continue }
                    if cursor > 0 && j < heard.count && heard[j] == words[cursor - 1].key { continue }
                    if i > 0 && cursor > 0 && heard[i - 1] != words[cursor - 1].key
                        && words[left..<cursor].contains(where: { $0.key == heard[i] }) { continue }
                }
                score -= skipped + (heard.count - j)
                if score > best {
                    best = score
                    end = k
                    gap = skipped
                    matchedEnd = result.ends.isEmpty ? nil : result.ends[j - 1]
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
        if let matchedEnd { lastEnd = matchedEnd }
        checks.formUnion(cursor..<(cursor + gap))
        cursor = end
    }
}

/// Nanosecond delays apply only to matches already received.
enum RevealTiming {
    static func wordDelay(backlog: Int, reduceMotion: Bool) -> UInt64 {
        guard !reduceMotion, backlog > 1 else { return 0 }
        return UInt64(min(55, 160 / (backlog - 1))) * 1_000_000
    }

    static func boundaryDelay(ahead: Bool, reduceMotion: Bool) -> UInt64 {
        if reduceMotion { return 120_000_000 }
        return ahead ? 140_000_000 : 300_000_000
    }
}
