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
