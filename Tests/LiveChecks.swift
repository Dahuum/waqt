import Foundation

@main
enum LiveChecks {
    static func timed(_ text: String, at start: TimeInterval) -> RecitationResult {
        let timestamps = text.indices.enumerated().map { Float($0.offset) * 0.05 }
        return RecitationResult(text, timestamps: timestamps, windowStart: start)
    }

    static func checkOverlappingAudio(_ corpus: WarshText) {
        // The end of Al-Qadr 2 and the beginning of Al-Qadr 3 are identical.
        let verse = MushafIndex.surahs[96] + 1
        let passage = Passage.all.first { ($0.first...$0.last).contains(verse) }!
        var t = RecitationTracker(corpus: corpus, passage: passage, start: verse)
        let boundary = t.ranges[verse]!.upperBound
        t.hear(timed("وما ادريك ما ليله القدر", at: 18))
        precondition(t.cursor == boundary)
        t.hear(timed("ادريك ما ليله القدر", at: 18.26))
        t.hear(timed("ليله القدر", at: 18.74))
        t.hear(RecitationResult("ليله القدر", timestamps: [0.1]))
        precondition(t.cursor == boundary && t.checks.isEmpty)
        t.hear(timed("ليله القدر", at: 20))
        precondition(t.cursor == boundary + 2)
        t.resetAudio()
        t.hear(timed("خير", at: 0))
        precondition(t.cursor == boundary + 3)

        var restart = RecitationTracker(corpus: corpus, passage: Passage(id: 1), start: 3)
        let start = restart.cursor
        restart.hear(timed("يوم الدين", at: 20))
        restart.hear("")
        restart.hear(timed("يوم الدين", at: 21))
        precondition(restart.cursor == start && restart.checks.isEmpty)
        restart.resetAudio()
        restart.hear(timed("يوم الدين", at: 0))
        precondition(restart.cursor == start && restart.checks.isEmpty)
        restart.hear(timed("ملك يوم الدين", at: 1))
        precondition(restart.cursor == start + 3 && restart.checks.isEmpty)

        var context = RecitationWindow()
        for _ in 0..<5 {
            precondition(context.frames(rate: 48000) == 172800)
            context.observe(advanced: false)
        }
        precondition(context.frames(rate: 48000) == 288000)
        context.observe(advanced: false)
        precondition(context.frames(rate: 16000) == 96000)
        context.observe(advanced: false)
        precondition(context.frames(rate: 48000) == 172800)
        context.observe(advanced: false)
        context.observe(advanced: false)
        precondition(context.frames(rate: 48000) == 288000)
        context.observe(advanced: true)
        precondition(context.frames(rate: 16000) == 57600)

        var fatiha = RecitationTracker(corpus: corpus, passage: Passage(id: 1), start: 7)
        fatiha.hear("غير المغضوب عليهم ولا")
        let finalWord = fatiha.cursor
        fatiha.hear("الضاالين")
        precondition(fatiha.cursor == finalWord)
        fatiha.hear("الضضالين")
        precondition(fatiha.cursor == fatiha.ranges[7]!.upperBound && fatiha.checks.isEmpty)
    }

    static func main() throws {
        var rolling = RecentAudio()
        var reference = [Float]()
        for size in [3, 5, 0, 12, 4, 23, 1, 7, 10] {
            let chunk = (0..<size).map { Float(reference.count + $0) }
            reference += chunk
            rolling.append(chunk, capacity: 17)
            for length in 0...17 {
                precondition(rolling.latest(length) == Array(reference.suffix(length)))
            }
        }
        rolling = RecentAudio()
        precondition(rolling.latest(17).isEmpty)
        for burst in 2...32 {
            let delay = RevealTiming.wordDelay(backlog: burst, reduceMotion: false)
            precondition(delay * UInt64(burst - 1) <= 160_000_000)
        }
        let corpus = WarshText(source: try String(contentsOfFile: "Resources/Warsh.txt"))!
        checkOverlappingAudio(corpus)
        let p = Passage(id: 1)
        var t = RecitationTracker(corpus: corpus, passage: p, start: 1)
        t.hear("")
        t.hear("noise 123")
        t.hear("اعوذ بالله من الشيطان الرجيم")
        precondition(t.cursor == 0)
        t.hear("بسم الله")
        precondition(t.cursor == 2)
        t.hear("بسم الله")
        t.hear("بسم")
        precondition(t.cursor == 2)
        t.hear("بسم الله الرحمن الرحيم")
        precondition(t.cursor == 4)
        t.hear("الحمد لله رب العلمين الرحمن الرحيم")
        precondition(t.cursor == t.ranges[2]!.upperBound)
        t.jump(to: 3)
        t.hear("يوم الدين")
        precondition(t.cursor == t.ranges[3]!.lowerBound)
        t.hear("ملك يوم الدين")
        precondition(t.checks.isEmpty && t.cursor == t.ranges[3]!.upperBound)
        t.jump(to: 3)
        t.hear("يوم الدين")
        t.hear("يوم الدين")
        precondition(t.checks == [t.ranges[3]!.lowerBound])
        t.hint()
        precondition(t.checks.count == 2)
        // A partial recognition may reuse the previous Allah in Al-Ikhlas.
        // It must not skip Ahad, even if that partial is repeated.
        let ikhlas = MushafIndex.surahs[111]
        let end = Passage(id: 480)
        var repeated = RecitationTracker(corpus: corpus, passage: end, start: ikhlas)
        let start = repeated.cursor
        repeated.hear("قل هو الله")
        repeated.hear("قل هو الله الصمد")
        repeated.hear("قل هو الله الصمد")
        precondition(repeated.cursor == start + 3 && repeated.checks.isEmpty)
        repeated.hear("قل هو الله احد الله الصمد")
        precondition(repeated.cursor == start + 6)
        // A truncated window from the previous ayah is not a new word.
        var stale = RecitationTracker(corpus: corpus, passage: p, start: 5)
        stale.hear("اهدنا الصرط المستقيم")
        stale.hear("صرط المستقيم")
        precondition(stale.cursor == stale.ranges[6]!.lowerBound)
        stale.hear("صرط الذين")
        precondition(stale.cursor == stale.ranges[6]!.lowerBound + 2)

        // Re-anchor on three corroborated words after a longer loss.
        var recovery = RecitationTracker(corpus: corpus, passage: p, start: 1)
        recovery.hear("الرحيم الحمد لله")
        precondition(recovery.cursor == 0)
        recovery.hear("الرحيم الحمد لله")
        precondition(recovery.cursor == 6 && recovery.checks == [0, 1, 2])
        precondition(RevealTiming.wordDelay(backlog: 1, reduceMotion: false) == 0)
        precondition(RevealTiming.wordDelay(backlog: 8, reduceMotion: false) <
                     RevealTiming.wordDelay(backlog: 2, reduceMotion: false))
        precondition(RevealTiming.wordDelay(backlog: 4, reduceMotion: true) == 0)
        precondition(RevealTiming.boundaryDelay(ahead: true, reduceMotion: false) <
                     RevealTiming.boundaryDelay(ahead: false, reduceMotion: false))

        var plan = MurajaaPlan()
        plan.noteChecks([3, 3, 4, 9000], for: p)
        let saved = try JSONEncoder().encode(plan)
        plan = try JSONDecoder().decode(MurajaaPlan.self, from: saved)
        precondition(plan.liveChecks?[p.id] == [3, 4] && plan.reviews.isEmpty)
        plan.grade(p, .firm, at: Date())
        precondition(plan.liveChecks?[p.id] == nil && plan.heard.isEmpty)

        for passage in Passage.all {
            var track = RecitationTracker(corpus: corpus, passage: passage, start: passage.first)
            for id in passage.first...passage.last {
                let tokens = track.words[track.ranges[id]!]
                precondition(!tokens.isEmpty && tokens.allSatisfy { !$0.key.isEmpty && $0.verse == id })
                let original = corpus.text(at: id, within: passage)
                let visible = tokens.map(\.text).joined(separator: " ")
                precondition(visible.filter { !$0.isWhitespace }.utf8.elementsEqual(
                    original.filter { !$0.isWhitespace }.utf8))
                // Even when the same word is spoken twice, each new sound
                // counts exactly once. Replaying a trailing slice must not
                // expose the next ayah when timestamps are unavailable.
                for index in track.ranges[id]! {
                    let result = timed(track.words[index].key, at: Double(index))
                    track.hear(result)
                    track.hear(result)
                    precondition(track.cursor == index + 1 && track.checks.isEmpty)
                }
                let tail = tokens.suffix(6).map(\.key)
                for index in tail.indices {
                    track.hear(tail[index...].joined(separator: " "))
                    precondition(track.cursor == track.ranges[id]!.upperBound)
                }
            }
        }
        print("Passed timed and overlapping speech, retries, adaptive windows, gap confirmation, hints, persistence and Warsh display fidelity.")
    }
}
