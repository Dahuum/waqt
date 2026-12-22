import Foundation

@main
enum LiveChecks {
    static func main() throws {
        let corpus = WarshText(source: try String(contentsOfFile: "Resources/Warsh.txt"))!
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
            let track = RecitationTracker(corpus: corpus, passage: passage, start: passage.first)
            for id in passage.first...passage.last {
                let tokens = track.words[track.ranges[id]!]
                precondition(!tokens.isEmpty && tokens.allSatisfy { !$0.key.isEmpty && $0.verse == id })
                let original = corpus.text(at: id, within: passage)
                let visible = tokens.map(\.text).joined(separator: " ")
                precondition(visible.filter { !$0.isWhitespace }.utf8.elementsEqual(
                    original.filter { !$0.isWhitespace }.utf8))
            }
        }
        print("Passed silence, partial results, repetitions, gap confirmation, hints, persistence and Warsh display fidelity.")
    }
}
