import Foundation

@main
enum ComparisonChecks {
    static func main() throws {
        let raw = try String(contentsOfFile: "Resources/Warsh.txt", encoding: .utf8)
        let text = WarshText(source: raw)!
        let index = WarshIndex(text)
        let a = WarshIndex.reference("53:54")!
        let b = WarshIndex.reference("55:11")!
        let c = WarshIndex.reference("55:14")!
        let pair = WarshComparison(a,b,corpus: text)
        precondition(pair.gaps == [WordingGap(left: 2..<4, right: 2..<4)])
        precondition(pair.prompt(second: false) == pair.left.prefix(2).joined(separator: " "))
        precondition(WarshComparison(b,c,corpus: text).gaps.isEmpty)
        precondition(WarshComparison.next(b) == b + 1)
        for s in 0..<114 {
            precondition(WarshComparison.next(WarshText.range(for: s).upperBound) == nil)
        }

        precondition(WordingGap.find([1,2,3], [1,3]) == [WordingGap(left: 1..<2,right: 1..<1)])
        precondition(WordingGap.find([1,3], [1,2,3]) == [WordingGap(left: 1..<1,right: 1..<2)])
        precondition(WordingGap.find([], [1]) == [WordingGap(left: 0..<0,right: 0..<1)])
        precondition(WordingGap.find([1,1,2], [1,2]) == [WordingGap(left: 1..<2,right: 1..<1)])
        precondition(WordingGap.find([1,2], [1,2,3]) == [WordingGap(left: 2..<2,right: 2..<3)])
        var markedDifferences = 0
        for group in index.groups(.whole,length: 1) {
            let first = group.hits[0].id
            for hit in group.hits.dropFirst() {
                precondition(WarshComparison(first,hit.id,corpus: text).gaps.isEmpty)
                if !WarshComparison(first,hit.id,corpus: text,marked: true).gaps.isEmpty { markedDifferences += 1 }
            }
        }
        precondition(markedDifferences > 0)
        let bridges = index.connections(from: 54, position: .opening, length: 2)
        let bridge = bridges.first { $0.id == 52 }!
        precondition(bridge.groups.contains { $0.hits.count == 32 && $0.total == 32 })
        for link in bridges {
            precondition(link.id != 54)
            for group in link.groups {
                precondition(Set(group.hits.map { Passage.surah($0.id) }) == [54,link.id])
            }
        }
        var selection = PhraseSelection()
        selection.tap(1)
        precondition(selection.phrase(pair.right) == pair.right[1])
        selection.tap(0)
        let phrase = selection.phrase(pair.right)
        precondition(phrase == pair.right.prefix(2).joined(separator: " "))
        let hits = Concordance(index.occurrences(phrase, sameLetters: true, position: .opening))
        precondition(hits.total == 32)
        for area in MatchArea.allCases {
            let buckets = area.groups(hits, corpus: text)
            precondition(buckets.values.flatMap { $0 }.reduce(0) { $0 + $1.spans.count } == 32)
        }
        selection.tap(2)
        selection.tap(3)
        precondition(selection.phrase(pair.right) == pair.right.suffix(2).joined(separator: " "))
        for split in MushafIndex.splitStarts {
            let p = Passage(id: split)
            let before = Passage(id: split-1)
            let id = p.first
            let left = WarshIndex.words(text.text(at: id, within: before)).count
            let spans = [0..<1, (left-1)..<(left+1), left..<(left+1)]
            let result = Concordance([VerseHit(id: id,spans: spans)])
            let groups = MatchArea.thumn.groups(result, corpus: text)
            precondition(groups[split-1]?.first?.spans == Array(spans.prefix(2)))
            precondition(groups[split]?.first?.spans == [spans[2]])
            for area in MatchArea.allCases {
                let buckets = area.groups(result, corpus: text)
                precondition(buckets.values.flatMap { $0 }.reduce(0) { $0 + $1.spans.count } == 3)
            }
        }
        var plan = MurajaaPlan()
        plan.savePair(0,1)
        plan.savePair(a,a)
        plan.savePair(a,6215)
        precondition(plan.practicePairs.isEmpty)
        plan.savePair(b,a,retry: true)
        plan.savePair(a,b,retry: true)
        plan.savePair(a,b)
        let restored = try JSONDecoder().decode(MurajaaPlan.self,from: JSONEncoder().encode(plan))
        precondition(restored.practicePairs.count == 1 && restored.practicePairs.first?.retries == 2)
        let backup = try plan.backupProgress()
        precondition(!String(decoding: backup,as: UTF8.self).contains("pairHistory"))
        precondition(plan.reviews.isEmpty && plan.heard.isEmpty && plan.liveChecks == nil)
        plan.removePair(b,a)
        precondition(plan.practicePairs.isEmpty)
        print("Passed gap alignment, all repeated whole ayat, continuation boundaries, connections and private pair storage.")
    }
}
