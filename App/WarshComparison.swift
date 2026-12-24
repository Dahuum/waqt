import Foundation

/// Consecutive gaps between common anchors. The original arrays are never edited.
struct WordingGap: Equatable {
    let left: Range<Int>
    let right: Range<Int>

    static func find<T: Equatable>(_ a: [T], _ b: [T]) -> [WordingGap] {
        let m = a.count, n = b.count
        var longest = Array(repeating: Array(repeating: 0, count: n + 1), count: m + 1)
        for i in a.indices.reversed() {
            for j in b.indices.reversed() {
                longest[i][j] = a[i] == b[j] ? 1 + longest[i+1][j+1]
                    : max(longest[i+1][j], longest[i][j+1])
            }
        }
        var gaps = [WordingGap]()
        var i = 0, j = 0
        while i < m || j < n {
            if i < m && j < n && a[i] == b[j] {
                i += 1
                j += 1
                continue
            }
            let start = i, other = j
            while i < m || j < n {
                if i < m && j < n && a[i] == b[j] { break }
                if j == n || (i < m && longest[i+1][j] >= longest[i][j+1]) { i += 1 }
                else { j += 1 }
            }
            gaps.append(WordingGap(left: start..<i, right: other..<j))
        }
        return gaps
    }
}

struct WarshComparison {
    let a: Int
    let b: Int
    let left: [String]
    let right: [String]
    let gaps: [WordingGap]

    init(_ a: Int, _ b: Int, corpus: WarshText, marked: Bool = false) {
        self.a = a
        self.b = b
        let one = LetterCatalog.breakdown(corpus.text(at: a))
        let two = LetterCatalog.breakdown(corpus.text(at: b))
        left = one.map(\.text)
        right = two.map(\.text)
        func keys(_ words: [LetterCatalog.Word]) -> [[UInt32]] {
            words.map { word in
                marked ? word.text.unicodeScalars.map(\.value) :
                    word.units.compactMap { $0.unicodeScalars.first?.value }
            }
        }
        gaps = WordingGap.find(keys(one), keys(two))
    }

    static func next(_ id: Int) -> Int? {
        guard (1...6214).contains(id), id < WarshText.range(for: Passage.surah(id)).upperBound else { return nil }
        return id + 1
    }

    // Only show the actual preceding words. Never suggest a word from the other verse.
    func prompt(second: Bool) -> String? {
        guard let first = gaps.first else { return nil }
        let end = second ? first.right.lowerBound : first.left.lowerBound
        guard end > 0 else { return nil }
        return (second ? right : left)[max(0,end-6)..<end].joined(separator: " ")
    }
}

/// Distinct repeated sequences, not the number of pairs of occurrences.
struct SurahBridge: Identifiable {
    let id: Int
    let groups: [RepeatGroup]
}

extension WarshIndex {
    func connections(from surah: Int, position: MatchPosition, length: Int) -> [SurahBridge] {
        guard MushafIndex.names.indices.contains(surah) else { return [] }
        let range = WarshText.range(for: surah)
        var grouped = [Int: [RepeatGroup]]()
        for group in groups(position, length: length) {
            if Task.isCancelled { return [] }
            guard group.hits.contains(where: { range.contains($0.id) }) else { continue }
            let sources = group.hits.filter { range.contains($0.id) }
            let others = Dictionary(grouping: group.hits.filter { !range.contains($0.id) }) {
                Passage.surah($0.id)
            }
            for (target,hits) in others {
                let pair = sources + hits
                grouped[target, default: []].append(RepeatGroup(hits: pair, total: pair.reduce(0) { $0 + $1.spans.count }))
            }
        }
        return grouped.map { SurahBridge(id: $0.key, groups: $0.value) }.sorted {
            $0.groups.count == $1.groups.count ? $0.id < $1.id : $0.groups.count > $1.groups.count
        }
    }
}

#if os(iOS)
import SwiftUI

struct ComparisonHome: View {
    @EnvironmentObject private var store: ReviewStore
    @State private var first = ""
    @State private var second = ""

    var body: some View {
        List {
            Section {
                NavigationLink { SurahConnections() } label: {
                    Label("Surah connections", systemImage: "point.3.connected.trianglepath.dotted")
                }
                NavigationLink { PairScreen(a: WarshIndex.reference("53:54")!, b: WarshIndex.reference("55:11")!) } label: {
                    Label("Same opening, different ending", systemImage: "arrow.triangle.branch")
                }
                NavigationLink { PairScreen(a: WarshIndex.reference("55:11")!, b: WarshIndex.reference("55:14")!) } label: {
                    Label("Same ayah, different continuation", systemImage: "repeat")
                }
            } header: { Text("Explore") }
            Section {
                TextField("First reference, e.g. 4:43", text: $first)
                TextField("Second reference, e.g. 5:7", text: $second)
                if let a = WarshIndex.reference(first), let b = WarshIndex.reference(second), a != b {
                    NavigationLink("Compare these ayat") { PairScreen(a: a, b: b) }
                } else if !first.isEmpty && !second.isEmpty {
                    Text("Choose two different references in Moroccan Warsh numbering.").foregroundStyle(.secondary)
                }
            } header: { Text("Compare by reference") } footer: {
                Text("Enter surah and ayah numbers separated by a colon. Arabic digits work too.")
            }
            SavedPairs()
        }
        .navigationTitle("Compare ayat")
    }
}

struct SavedPairs: View {
    @EnvironmentObject private var store: ReviewStore

    var body: some View {
        let pairs = store.plan.practicePairs
        if !pairs.isEmpty {
            Section("My practice pairs") {
                ForEach(pairs) { pair in
                    NavigationLink {
                        PairScreen(a: pair.first, b: pair.second, practice: true)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(Passage.reference(pair.first) + " · " + Passage.reference(pair.second))
                            if pair.retries > 0 {
                                Text("Practice requests · \(pair.retries)").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                    .swipeActions {
                        Button("Remove", role: .destructive) {
                            store.update { $0.removePair(pair.first, pair.second) }
                        }
                    }
                }
            }
        }
    }
}

struct PairChooser: View {
    let hits: [VerseHit]
    @State private var first: Int?
    var body: some View {
        List {
            if let first {
                Section("First ayah") {
                    Text(Passage.reference(first))
                    Button("Choose a different first ayah") { self.first = nil }
                }
            }
            Section(first == nil ? "Choose the first ayah" : "Compare with") {
                ForEach(hits) { hit in
                    if let first {
                        if hit.id != first {
                            NavigationLink(Passage.reference(hit.id)) { PairScreen(a: first, b: hit.id) }
                        }
                    } else {
                        Button(Passage.reference(hit.id)) { first = hit.id }
                    }
                }
            }
        }.navigationTitle("Compare ayat")
    }
}

private struct SurahConnections: View {
    @State private var surah = 54
    @State private var position = MatchPosition.anywhere
    @State private var length = 3
    @State private var results: [SurahBridge]?

    var body: some View {
        List {
            Section {
                Picker("Surah", selection: $surah) {
                    ForEach(MushafIndex.names.indices, id: \.self) { index in
                        Text("\(index + 1) · \(MushafIndex.names[index])").tag(index)
                    }
                }
                PositionPicker(position: $position)
                if position != .whole {
                    Stepper("Words in a row · \(length)", value: $length, in: 1...24)
                }
            } footer: {
                Text("Each bar counts distinct sequences shared with the selected surah. Repeating a sequence many times still counts once.")
            }
            if let results {
                if results.isEmpty {
                    Text("No other surah shares wording at this length. Try fewer words.")
                } else {
                    Section("Connected surahs · \(results.count)") {
                        ForEach(results) { link in
                            NavigationLink {
                                ConnectionGroups(source: surah, link: link)
                            } label: {
                                VStack(alignment: .leading) {
                                    LabeledContent(MushafIndex.names[link.id], value: String(link.groups.count))
                                    ProgressView(value: Double(link.groups.count), total: Double(results[0].groups.count))
                                        .accessibilityHidden(true)
                                }.padding(.vertical, 4)
                            }
                        }
                    }
                }
            } else { ProgressView("Mapping shared wording…") }
        }
        .navigationTitle("Surah connections")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: "\(surah)-\(position.rawValue)-\(length)") {
            results = nil
            let links = await WarshLookup.shared.connections(from: surah, position: position, length: length)
            if !Task.isCancelled { results = links }
        }
    }
}

private struct ConnectionGroups: View {
    let source: Int
    let link: SurahBridge
    var body: some View {
        List {
            Section(MushafIndex.names[source] + " · " + MushafIndex.names[link.id]) {
                ForEach(link.groups) { group in
                    NavigationLink {
                        RepetitionDetail(group: group)
                    } label: {
                        if let corpus = WarshText.bundled {
                            VStack(alignment: .leading) {
                                comparisonText(group.phrase(in: corpus))
                                Text("\(group.hits.count) ayat in these two surahs").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }.navigationTitle("Shared wording").navigationBarTitleDisplayMode(.inline)
    }
}

private func comparisonText(_ value: String) -> some View {
    Text(verbatim: value)
        .font(.custom("ScheherazadeNew-Regular", size: 27, relativeTo: .body))
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .trailing)
}

struct PairScreen: View {
    let a: Int
    let b: Int
    var practice = false
    @State private var marked = false
    @EnvironmentObject private var store: ReviewStore
    @Environment(\.horizontalSizeClass) private var size
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if let corpus = WarshText.bundled {
            let comparison = WarshComparison(a, b, corpus: corpus, marked: marked)
            if practice {
                PairExercise(pair: comparison, corpus: corpus)
            } else {
                details(comparison, corpus: corpus)
            }
        } else { Text("The Warsh text couldn’t be loaded.") }
    }

    private func details(_ pair: WarshComparison, corpus: WarshText) -> some View {
        let saved = store.plan.practicePairs.contains { $0.first == min(a,b) && $0.second == max(a,b) }
        let layout = size == .regular && !typeSize.isAccessibilitySize
            ? AnyLayout(HStackLayout(alignment: .top, spacing: 20))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: 20))
        return List {
            Section {
                Picker("Compare", selection: $marked) {
                    Text("Base letters").tag(false)
                    Text("Include marks").tag(true)
                }.pickerStyle(.segmented)
                layout {
                    PairVerse(gid: a, corpus: corpus, ranges: pair.gaps.map(\.left))
                    PairVerse(gid: b, corpus: corpus, ranges: pair.gaps.map(\.right))
                }
            } footer: {
                Text(pair.gaps.isEmpty
                    ? (marked ? "The written words and their marks match." : "The base letters match. Include marks to check the written forms.")
                    : "Highlighted words differ. The alignment compares words in order. Verse numbers and division signs are excluded.")
            }
            Section {
                NavigationLink {
                    PairExercise(pair: pair, corpus: corpus)
                } label: { Label("Practice from memory", systemImage: "eye.slash") }
                Button {
                    store.update { plan in
                        if saved { plan.removePair(a,b) } else { plan.savePair(a,b) }
                    }
                } label: {
                    Label(saved ? "Remove from practice" : "Save for practice", systemImage: saved ? "bookmark.fill" : "bookmark")
                }
            }
            if !pair.gaps.isEmpty {
                Section("Differences · \(pair.gaps.count)") {
                    ForEach(pair.gaps.indices, id: \.self) { i in
                        DifferenceCard(pair: pair, gap: pair.gaps[i], marked: marked)
                    }
                }
            }
        }.navigationTitle("Compare ayat").navigationBarTitleDisplayMode(.inline)
    }
}

private struct PairVerse: View {
    let gid: Int
    let corpus: WarshText
    let ranges: [Range<Int>]

    private func display() -> AttributedString {
        let text = corpus.text(at: gid)
        let words = WarshIndex.words(text)
        var result = AttributedString()
        var cursor = text.startIndex
        for range in ranges where !range.isEmpty {
            let start = words[range.lowerBound].startIndex
            let end = words[range.upperBound - 1].endIndex
            result += AttributedString(String(text[cursor..<start]))
            var run = AttributedString(String(text[start..<end]))
            run.backgroundColor = Color.yellow.opacity(0.32)
            result += run
            cursor = end
        }
        result += AttributedString(String(text[cursor...]))
        return result
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(Passage.reference(gid)).font(.headline)
            Text(display())
                .font(.custom("ScheherazadeNew-Regular", size: 27, relativeTo: .body))
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }
}

private struct DifferenceCard: View {
    let pair: WarshComparison
    let gap: WordingGap
    let marked: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            side(pair.a, words: pair.left, span: gap.left)
            Divider()
            side(pair.b, words: pair.right, span: gap.right)
            ForEach(0..<min(gap.left.count, gap.right.count), id: \.self) { i in
                let left = pair.left[gap.left.lowerBound + i]
                let right = pair.right[gap.right.lowerBound + i]
                DisclosureGroup("Letter comparison · \(i+1)") {
                    LetterContrast(first: left, second: right, marked: marked)
                }
            }
        }.padding(.vertical, 6)
    }

    private func side(_ id: Int, words: [String], span: Range<Int>) -> some View {
        VStack(alignment: .leading) {
            Text(Passage.reference(id)).font(.subheadline.bold()).foregroundStyle(.secondary)
            if span.isEmpty {
                Text(span.lowerBound == words.count ? "Ayah ends here" : "No corresponding word here")
                    .font(.callout)
            } else {
                comparisonText(words[span].joined(separator: " "))
            }
        }
    }
}

private struct LetterContrast: View {
    let first: String
    let second: String
    let marked: Bool

    private func keys(_ units: [String]) -> [[UInt32]] {
        units.map { marked ? $0.unicodeScalars.map(\.value) : $0.unicodeScalars.prefix(1).map(\.value) }
    }

    var body: some View {
        let a = LetterCatalog.breakdown(first).flatMap(\.units)
        let b = LetterCatalog.breakdown(second).flatMap(\.units)
        let changes = WordingGap.find(keys(a),keys(b))
        VStack(spacing: 8) {
            line(a, differences: changes.map(\.left))
            line(b, differences: changes.map(\.right))
        }
    }

    private func line(_ units: [String], differences: [Range<Int>]) -> some View {
        var result = AttributedString()
        for i in units.indices {
            var unit = AttributedString(units[i])
            if differences.contains(where: { $0.contains(i) }) {
                unit.backgroundColor = Color.yellow.opacity(0.4)
            }
            result += unit
        }
        return Text(result).font(.custom("ScheherazadeNew-Regular", size: 32, relativeTo: .body))
            .frame(maxWidth: .infinity, alignment: .trailing)
    }
}

private struct PairExercise: View {
    let pair: WarshComparison
    let corpus: WarshText
    @EnvironmentObject private var store: ReviewStore
    @State private var second = false
    @State private var revealed = false
    @State private var recorded = false

    var body: some View {
        let gid = second ? pair.b : pair.a
        let same = pair.gaps.isEmpty
        List {
            Picker("Practice", selection: $second) {
                Text(Passage.reference(pair.a)).tag(false)
                Text(Passage.reference(pair.b)).tag(true)
            }.pickerStyle(.segmented).onChange(of: second) { _ in reset() }
            Section(Passage.reference(gid)) {
                if same {
                    comparisonText(corpus.text(at: gid))
                    Text("What comes next in this surah? It may end here.")
                } else if let prompt = pair.prompt(second: second) {
                    Text("Recite from these words to the end of the ayah.")
                    comparisonText(prompt)
                } else {
                    Text("Recite the ayah from its beginning, then check your wording.")
                }
                if !revealed {
                    Button("Reveal and check") { revealed = true }
                        .buttonStyle(.borderedProminent)
                }
            }
            if revealed {
                Section("Check your recitation") {
                    if same {
                        if let next = WarshComparison.next(gid) {
                            PairVerse(gid: next, corpus: corpus, ranges: [])
                        } else { Text("This is the last ayah of the surah.") }
                    } else {
                        PairVerse(gid: gid, corpus: corpus, ranges: pair.gaps.map { second ? $0.right : $0.left })
                    }
                }
                Section {
                    if recorded {
                        Label("Saved in My practice pairs", systemImage: "checkmark.circle")
                    } else {
                        Button("I mixed them up · save for practice") {
                            recorded = store.update { $0.savePair(pair.a,pair.b,retry: true) }
                        }
                    }
                    Button("Practice the other ayah") { second.toggle(); reset() }
                    Button("Try again") { reset() }
                } footer: { Text("This exercise never changes your thumn grade or listener confirmations.") }
            }
        }.navigationTitle("Practice pair").navigationBarTitleDisplayMode(.inline)
    }
    private func reset() { revealed = false; recorded = false }
}
#endif
