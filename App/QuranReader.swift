import SwiftUI

struct QuranLibrary: View {
    @EnvironmentObject private var store: ReviewStore
    @State private var query = ""

    @State private var crossings = [CrossingHit]()
    @State private var results = Concordance()
    private enum Spelling { case flexible, same, inside }
    @State private var spelling = Spelling.flexible
    private var sameLetters: Bool { spelling == .same }
    @State private var selectedSurah: Int?
    @State private var position = MatchPosition.anywhere
    private var searchKey: String { position.rawValue + (spelling == .inside ? "2" : sameLetters ? "1" : "0") + query }
    @State private var completedQuery = ""

    var body: some View {
        let matches = WarshText.matchingSurahs(query)
        List {
            if query.isEmpty, let saved = store.plan.readingPlace, (1...6214).contains(saved) {
                Section("Your bookmark") {
                    NavigationLink {
                        QuranReader(surah: Passage.surah(saved), start: saved)
                    } label: {
                        Label(Passage.reference(saved), systemImage: "bookmark.fill")
                            .foregroundStyle(.tint)
                    }
                }
            }
            if query.isEmpty {
                NavigationLink {
                    ComparisonHome()
                } label: {
                    Label("Compare ayat", systemImage: "rectangle.split.2x1")
                }
                NavigationLink {
                    RepetitionMap(source: nil)
                } label: {
                    Label("Repeated wording", systemImage: "square.stack.3d.up")
                }
                NavigationLink {
                    LetterExplorer()
                } label: {
                    Label("Letter explorer", systemImage: "character.book.closed")
                }
                NavigationLink {
                    PageLibrary()
                } label: {
                    Label("Find a mushaf page", systemImage: "book.closed")
                }
            }
            if !matches.isEmpty || (completedQuery == searchKey && results.hits.isEmpty && crossings.isEmpty) {
                Section("Moroccan Warsh · ورش عن نافع") {
                    if matches.isEmpty && completedQuery == searchKey && results.hits.isEmpty && crossings.isEmpty {
                        Text("No match. Try an Arabic phrase, a surah name or a Warsh reference like 2:1.").foregroundStyle(.secondary)
                    }
                    ForEach(matches, id: \.self) { surah in
                        NavigationLink {
                            QuranReader(surah: surah)
                        } label: {
                            HStack(spacing: 12) {
                                Text(String(surah + 1)).font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary).frame(minWidth: 24)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(MushafIndex.names[surah]).font(.headline)
                                    Text("\(WarshText.range(for: surah).count) ayat")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(MushafIndex.arabic[surah]).font(.title2)
                            }.padding(.vertical, 4)
                        }
                    }
                }
            }
            if !query.contains(":") && !RecitationTracker.normalize(query).isEmpty {
                Section {
                    if spelling != .inside { PositionPicker(position: $position) }
                    Picker("Spelling", selection: $spelling) {
                        Text("Flexible").tag(Spelling.flexible)
                        Text("Same letters").tag(Spelling.same)
                        Text("Inside word").tag(Spelling.inside)
                    }
                } footer: {
                    switch spelling {
                    case .inside:
                        Text("Enter one letter sequence. Counts overlapping matches and highlights each containing word. Marks are ignored.")
                    case .same:
                        Text("Counts whole words with the same letters. Vowel marks and elongation marks are ignored.")
                    case .flexible:
                        Text("Groups some spelling variants. Across-ayah matches appear separately under Anywhere.")
                    }
                }
            }
            if completedQuery == searchKey && !crossings.isEmpty {
                Section("Across ayat · \(crossings.count)") {
                    ForEach(crossings, id: \.self) { hit in
                        NavigationLink {
                            QuranReader(surah: Passage.surah(hit.first), start: hit.first)
                        } label: {
                            VStack(alignment: .leading) {
                                Text(Passage.reference(hit.first) + " – " + Passage.reference(hit.last))
                                Text("Word \(hit.start + 1) through word \(hit.stop) of the last ayah")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            if !query.isEmpty && completedQuery != searchKey {
                ProgressView("Searching offline…")
            } else if !query.isEmpty && !results.hits.isEmpty {
                if query.contains(":") {
                    VerseResults(hits: results.hits)
                } else {
                    ConcordanceResults(result: results, selected: $selectedSurah)
                }
            }
        }
        .navigationTitle("Quran")
        .searchable(text: $query, prompt: "Surah, Arabic words or 2:1")
        .task(id: searchKey) {
            let key = searchKey
            let input = query
            crossings = []
            selectedSurah = nil
            guard input.contains(":") || !RecitationTracker.normalize(input).isEmpty else {
                results = Concordance()
                completedQuery = key
                return
            }
            do { try await Task.sleep(nanoseconds: 160_000_000) } catch { return }
            if spelling == .inside && !input.contains(":") {
                let fragments = await WarshLookup.shared.fragments(input)
                guard !Task.isCancelled, key == searchKey else { return }
                results = fragments
                completedQuery = key
                return
            }
            let found = await WarshLookup.shared.results(for: input, sameLetters: sameLetters, position: position)
            guard !Task.isCancelled, key == searchKey else { return }
            if position == .anywhere && !input.contains(":") {
                let extra = await WarshLookup.shared.crossing(input, sameLetters: sameLetters)
                guard !Task.isCancelled, key == searchKey else { return }
                crossings = extra
            }
            results = found
            completedQuery = key
        }
    }
}

private struct ConcordanceResults: View {
    let result: Concordance
    @Binding var selected: Int?

    @State private var area = MatchArea.surah

    var body: some View {
        let buckets = WarshText.bundled.map { area.groups(result, corpus: $0) } ?? [:]
        let visible = selected.flatMap { buckets[$0] } ?? result.hits
        let count = visible.reduce(0) { $0 + $1.spans.count }
        let surahs = Set(visible.map { Passage.surah($0.id) }).count
        Section {
            HStack {
                statistic(count, count == 1 ? "Occurrence" : "Occurrences")
                Divider()
                statistic(visible.count, visible.count == 1 ? "Ayah" : "Ayat")
                Divider()
                statistic(surahs, surahs == 1 ? "Surah" : "Surahs")
            }.padding(.vertical, 4)
            Picker("Group by", selection: Binding(get: { area }, set: {
                selected = nil
                area = $0
            })) {
                ForEach(MatchArea.allCases, id: \.self) { option in Text(option.rawValue).tag(option) }
            }
            Picker("Show", selection: $selected) {
                Text("All matches").tag(nil as Int?)
                ForEach(buckets.keys.sorted(), id: \.self) { number in
                    let total = buckets[number]?.reduce(0) { $0 + $1.spans.count } ?? 0
                    Text("\(area.label(number)) · \(total)").tag(Optional(number))
                }
            }
        } footer: {
            if area == .thumn { Text("Thumns are numbered 1–480. Each match is counted where its first word appears.") }
        }
        Section("Matching ayat") { VerseResults(hits: visible) }
    }

    private func statistic(_ value: Int, _ title: String) -> some View {
        VStack(spacing: 3) {
            Text(String(value)).font(.title2.bold().monospacedDigit())
            Text(title).font(.caption).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity)
    }
}

private struct VerseResults: View {
    let hits: [VerseHit]
    var compareWith: Int? = nil
    var ordered = false

    private func highlighted(_ text: String, hit: VerseHit) -> Text {
        guard !hit.spans.isEmpty else { return Text(verbatim: text) }
        let words = WarshIndex.words(text)
        var output = AttributedString()
        var cursor = text.startIndex
        for span in hit.spans {
            let start = max(cursor, words[span.lowerBound].startIndex)
            let end = words[span.upperBound - 1].endIndex
            guard start < end else { continue }
            output += AttributedString(String(text[cursor..<start]))
            var match = AttributedString(String(text[start..<end]))
            match.backgroundColor = Color.yellow.opacity(0.32)
            output += match
            cursor = end
        }
        output += AttributedString(String(text[cursor...]))
        return Text(output)
    }
    var body: some View {
        ForEach(hits) { hit in
            let id = hit.id
            NavigationLink {
                if let compareWith {
                    PairScreen(a: compareWith, b: id)
                } else {
                    QuranReader(surah: Passage.surah(id), start: id)
                }
            } label: {
                VStack(alignment: .leading, spacing: 6) {
                    Text("\(Passage.reference(id)) · p. \(MuhammadiPages.page(containing: id))")
                        .font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                    if let corpus = WarshText.bundled {
                        if ordered {
                            let count = hit.spans.reduce(0) { $0 + $1.count }
                            Text("\(count) shared in order").font(.caption.bold()).foregroundStyle(.tint)
                        } else if hit.spans.count > 1 {
                            Text("\(hit.spans.count) occurrences").font(.caption.bold()).foregroundStyle(.tint)
                        }
                        highlighted(corpus.text(at: id), hit: hit)
                            .font(.custom("ScheherazadeNew-Regular", size: 24, relativeTo: .body))
                            .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .trailing)
                    }
                }.padding(.vertical, 4)
            }
        }
    }
}

struct PositionPicker: View {
    @Binding var position: MatchPosition

    var body: some View {
        Picker("Match", selection: $position) {
            ForEach(MatchPosition.allCases, id: \.self) { item in
                Text(LocalizedStringKey(item.rawValue)).tag(item)
            }
        }
    }
}

private struct RepetitionMap: View {
    let source: Int?
    @State private var position = MatchPosition.whole
    @State private var length = 3
    @State private var groups: [RepeatGroup]?
    @State private var across = false
    @State private var surah: Int?
    private var key: String { position.rawValue + String(length) + ":" + String(surah ?? -1) + ":" + String(across) }

    var body: some View {
        List {
            Section {
                if let source {
                    Text(Passage.reference(source)).font(.headline)
                    if let corpus = WarshText.bundled {
                        Text(verbatim: corpus.text(at: source))
                            .font(.custom("ScheherazadeNew-Regular", size: 24, relativeTo: .body))
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                }
                PositionPicker(position: $position)
                if source == nil {
                    Picker("Include a surah", selection: $surah) {
                        Text("All surahs").tag(nil as Int?)
                        ForEach(MushafIndex.names.indices, id: \.self) { i in
                            Text("\(i + 1) · \(MushafIndex.names[i])").tag(Optional(i))
                        }
                    }
                }
                Toggle("Repeated across surahs", isOn: $across)
                if position != .whole {
                    Picker("Words in a row", selection: $length) {
                        ForEach(1...24, id: \.self) { count in
                            Text(String(count)).tag(count)
                        }
                    }
                }
            } footer: {
                Text("Same letters in at least two ayat. Vowel marks and ayah numbers are ignored. Counts cover the whole Quran, including the selected ayah. A surah filter keeps groups with at least one hit there.")
            }
            if let groups {
                if groups.isEmpty {
                    Text("No repeats here. Try a shorter phrase or another match type.")
                } else {
                    Section(String(groups.count) + (groups.count == 1 ? " group" : " groups")) {
                        ForEach(groups) { group in
                            NavigationLink {
                                RepetitionDetail(group: group)
                            } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    if let corpus = WarshText.bundled {
                                        Text(verbatim: group.phrase(in: corpus))
                                            .font(.custom("ScheherazadeNew-Regular", size: 25, relativeTo: .body))
                                            .frame(maxWidth: .infinity, alignment: .trailing)
                                    }
                                    Text("\(group.total) occurrences · \(group.hits.count) ayat · \(group.surahs.count) surahs")
                                        .font(.subheadline).foregroundStyle(.secondary)
                                }.padding(.vertical, 4)
                            }
                        }
                    }
                }
            } else {
                ProgressView("Finding repeated wording…")
            }
        }
        .navigationTitle("Repeated wording")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: key) {
            groups = nil
            let found = await WarshLookup.shared.filteredGroups(position, length: length, source: source, surah: surah, across: across)
            if !Task.isCancelled { groups = found }
        }
    }
}

struct RepetitionDetail: View {
    let group: RepeatGroup
    @State private var selected: Int?

    var body: some View {
        List {
            if let corpus = WarshText.bundled {
                Text(verbatim: group.phrase(in: corpus))
                    .font(.custom("ScheherazadeNew-Regular", size: 28, relativeTo: .body))
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            if group.hits.count == 2 {
                NavigationLink("Compare both ayat") { PairScreen(a: group.hits[0].id, b: group.hits[1].id) }
            } else {
                NavigationLink("Choose two ayat to compare") { PairChooser(hits: group.hits) }
            }
            ConcordanceResults(result: Concordance(group.hits), selected: $selected)
        }
        .navigationTitle("All occurrences")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct SharedWording: View {
    let source: Int
    @State private var minimum = 0
    @State private var matches: [VerseHit]?
    var body: some View {
        List {
            Section(Passage.reference(source)) {
                if let corpus = WarshText.bundled {
                    Text(verbatim: corpus.text(at: source))
                        .font(.custom("ScheherazadeNew-Regular", size: 26, relativeTo: .body))
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
                NavigationLink {
                    PhraseFinder(source: source)
                } label: {
                    Label("Search words from this ayah", systemImage: "text.cursor")
                }
                NavigationLink {
                    AyahLetters(gid: source)
                } label: {
                    Label("Word and letter details", systemImage: "textformat")
                }
                NavigationLink {
                    RepetitionMap(source: source)
                } label: {
                    Label("Explore repeats in this ayah", systemImage: "square.stack.3d.up")
                }
                Picker("Match", selection: $minimum) {
                    Text("Consecutive · 3+").tag(0)
                    ForEach([1, 2, 3, 4, 5, 8], id: \.self) { n in
                        Text("In order · \(n)+").tag(n)
                    }
                }
                Text(minimum == 0
                     ? "Shows the longest run of at least three consecutive words with flexible spelling."
                     : "Same base letters in the same order, with gaps allowed. Ranked by the share of both ayat that matches. Tap to compare.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            if let matches {
                if matches.isEmpty { Text("No other ayah shares a phrase of this length.") }
                Section("Other ayat · " + String(matches.count)) {
                    VerseResults(hits: matches, compareWith: source, ordered: minimum > 0)
                }
            } else {
                ProgressView("Comparing ayat…")
            }
        }
        .navigationTitle("Shared wording")
        .task(id: minimum) {
            let threshold = minimum
            matches = nil
            let found: [VerseHit]
            if threshold == 0 {
                found = await WarshLookup.shared.related(to: source)
            } else {
                found = await WarshLookup.shared.ordered(source, minimum: threshold)
            }
            guard !Task.isCancelled, threshold == minimum else { return }
            matches = found
        }
    }
}

private struct PageLibrary: View {
    @EnvironmentObject private var store: ReviewStore
    @State private var query = ""

    var body: some View {
        let digits = query.compactMap(\.wholeNumberValue).map(String.init).joined()
        let pages = MuhammadiPages.numbers.filter { query.isEmpty || String($0) == digits }
        List {
            Section {
                if query.isEmpty, let saved = store.plan.readingPlace, (1...6214).contains(saved) {
                    NavigationLink("Bookmark · " + Passage.reference(saved)) {
                        QuranReader(page: MuhammadiPages.page(containing: saved), start: saved)
                    }
                }
                Text("Mushaf.ma pages 3–640. Complete ayat are grouped by page and reflow to fit your screen.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            if pages.isEmpty { Text("Enter a page number from 3 to 640.") }
            ForEach(pages, id: \.self) { page in
                NavigationLink {
                    QuranReader(page: page)
                } label: {
                    HStack {
                        Text(String(page)).monospacedDigit().foregroundStyle(.tint).frame(width: 44)
                        Text(Passage.reference(MuhammadiPages.verses(page).lowerBound))
                    }
                }
            }
        }
        .navigationTitle("Mushaf pages")
        .searchable(text: $query, prompt: "Page number")
    }
}

private enum ReadingMode: String, CaseIterable {
    case read = "Read"
    case cue = "First word"
    case recall = "Hidden"
}

struct QuranReader: View {
    @EnvironmentObject private var store: ReviewStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("reader.fontSize") private var fontSize = 32
    @State private var mode: ReadingMode
    @State private var revealed: Set<Int> = []
    @State private var showJump = false
    private let passage: Passage?
    private let voicePractice: Bool
    @State private var page: Int? = nil
    private let initialVerses: ClosedRange<Int>
    private var verses: ClosedRange<Int> { page.map(MuhammadiPages.verses) ?? initialVerses }

    init(cue: Int) {
        initialVerses = cue...cue
        start = cue
        passage = nil
        voicePractice = false
        _mode = State(initialValue: .cue)
    }

    init(page: Int, start: Int? = nil) {
        _page = State(initialValue: page)
        initialVerses = MuhammadiPages.verses(page)
        self.start = start ?? initialVerses.lowerBound
        passage = nil
        voicePractice = false
        _mode = State(initialValue: .read)
    }
    private let start: Int

    init(surah: Int, start: Int? = nil) {
        let range = WarshText.range(for: surah)
        initialVerses = range
        self.start = start ?? range.lowerBound
        passage = nil
        voicePractice = false
        _mode = State(initialValue: .read)
    }

    init(passage: Passage, start: Int? = nil, voicePractice: Bool = false) {
        self.voicePractice = voicePractice
        self.passage = passage
        initialVerses = passage.first...passage.last
        self.start = start ?? passage.first
        _mode = State(initialValue: .recall)
    }

    private var title: String {
        if let page { return "Page \(page)" }
        if let p = passage { return "Hizb \(p.hizb) · Thumn \(p.position)" }
        return MushafIndex.names[Passage.surah(start)]
    }

    var body: some View {
        VStack(spacing: 0) {
            if let corpus = WarshText.bundled {
                Picker("Recitation mode", selection: $mode) {
                    ForEach(ReadingMode.allCases, id: \.self) { Text($0.rawValue) }
                }
                .pickerStyle(.segmented).padding(.horizontal).padding(.vertical, 8)
                .onChange(of: mode) { _ in revealed.removeAll() }
                reader(corpus)
                    .id(page)
                    .safeAreaInset(edge: .bottom, spacing: 0) {
                        if voicePractice, let passage {
                            VoicePracticeBar(passage: passage, readerCovered: showJump).id(passage.id)
                        }
                    }
                if let page {
                    pageControls(page)
                        .padding(.horizontal).padding(.vertical, 8)
                }
            } else {
                Text("The Warsh text couldn’t be loaded. Please use your printed mushaf.")
                    .padding()
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Menu {
                    Button { showJump = true } label: { Label("Go to ayah", systemImage: "number") }
                    Picker("Text size", selection: $fontSize) {
                        ForEach([26, 32, 38, 44], id: \.self) { Text("\($0) pt").tag($0) }
                    }
                    if !revealed.isEmpty {
                        Button("Hide revealed ayat") { revealed.removeAll() }
                    }
                } label: {
                    Label("Reading options", systemImage: "textformat.size")
                }
            }
        }
    }

    @ViewBuilder
    private func pageControls(_ current: Int) -> some View {
        let controls = HStack {
            Button { movePage(current - 1) } label: {
                Label("Previous page", systemImage: "chevron.backward")
                    .labelStyle(.iconOnly).frame(minWidth: 34, minHeight: 30)
            }.disabled(current == MuhammadiPages.numbers.lowerBound)
            Spacer()
            Text(Passage.reference(verses.lowerBound))
                .font(.subheadline.weight(.medium)).lineLimit(2)
            Spacer()
            Button { movePage(current + 1) } label: {
                Label("Next page", systemImage: "chevron.forward")
                    .labelStyle(.iconOnly).frame(minWidth: 34, minHeight: 30)
            }.disabled(current == MuhammadiPages.numbers.upperBound)
        }
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            controls.buttonStyle(.glass)
        } else {
            controls.buttonStyle(.bordered)
        }
        #else
        controls.buttonStyle(.bordered)
        #endif
    }

    private func movePage(_ target: Int) {
        guard MuhammadiPages.numbers.contains(target) else { return }
        revealed.removeAll()
        page = target
    }

    private func reader(_ corpus: WarshText) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    if mode != .read {
                        Text("Recite, then tap an ayah to check it. Tap again to hide it.")
                            .font(.callout).foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical)
                    }
                    ForEach(Array(verses), id: \.self) { verse in
                        row(verse, corpus: corpus)
                            .id(verse)
                    }
                    if passage != nil {
                        Button("Return to self-grading") { dismiss() }
                            .buttonStyle(.borderedProminent).padding()
                    }
                }.padding(.horizontal, 20)
            }
            .task {
                if verses.contains(start), start != verses.lowerBound {
                    await Task.yield()
                    proxy.scrollTo(start, anchor: .top)
                }
            }
            .sheet(isPresented: $showJump) {
                NavigationStack {
                    List(Array(verses), id: \.self) { id in
                        Button(Passage.reference(id)) {
                            proxy.scrollTo(id, anchor: .top)
                            showJump = false
                        }
                    }
                    .navigationTitle("Go to ayah")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar { Button("Cancel") { showJump = false } }
                }
            }
        }
    }

    private func row(_ id: Int, corpus: WarshText) -> some View {
        let text = corpus.text(at: id, within: passage)
        let visible = mode == .read || revealed.contains(id)
        let saved = passage.map { store.plan.bookmarks[$0.id] == id } ?? (store.plan.readingPlace == id)
        let surah = Passage.surah(id)
        return VStack(spacing: 12) {
            if id == MushafIndex.surahs[surah] {
                Text(MushafIndex.arabic[surah]).font(.title.bold()).padding(.top)
                if visible, let opening = corpus.opening(for: surah) {
                    Text(verbatim: opening)
                        .font(.custom("ScheherazadeNew-Regular", size: 26, relativeTo: .body))
                        .multilineTextAlignment(.center)
                }
            }
            HStack {
                Text(Passage.reference(id)).font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                Spacer()
                if mode == .read && passage == nil {
                    NavigationLink {
                        SharedWording(source: id)
                    } label: {
                        Image(systemName: "text.magnifyingglass").frame(width: 44, height: 44)
                    }.accessibilityLabel("Find shared wording for " + Passage.reference(id))
                }
                Button {
                    if let p = passage {
                        store.update { $0.resume(p, at: id) }
                    } else {
                        store.update { $0.readingPlace = saved ? nil : id }
                    }
                } label: {
                    Image(systemName: saved ? "bookmark.fill" : "bookmark")
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel(passage != nil ? "Resume review here" :
                                    saved ? "Remove reading bookmark" : "Bookmark this ayah")
            }
            if mode == .read {
                arabic(text)
            } else {
                Button {
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
                        if visible { revealed.remove(id) } else { revealed.insert(id) }
                    }
                } label: {
                    Group {
                        if visible {
                            arabic(text)
                        } else if mode == .cue {
                            arabic(WarshText.cue(for: text) + " …")
                        } else {
                            Label("Reveal ayah", systemImage: "eye")
                                .foregroundStyle(.tint).padding()
                                .frame(maxWidth: .infinity)
                                .background(.quaternary, in: RoundedRectangle(cornerRadius: 16))
                        }
                    }.contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint(visible ? "Hide ayah" : "Show full ayah")
            }
            Divider().padding(.top, 8)
        }
    }

    private func arabic(_ text: String) -> some View {
        Text(verbatim: text)
            .font(.custom("ScheherazadeNew-Regular", size: CGFloat(fontSize), relativeTo: .body))
            .lineSpacing(8)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .environment(\.layoutDirection, .rightToLeft)
    }
}


private struct PhraseFinder: View {
    let source: Int
    @State private var selection = PhraseSelection()
    @State private var result: Concordance?
    @State private var selected: Int?
    @State private var position = MatchPosition.anywhere
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        let words = LetterCatalog.breakdown(WarshText.bundled?.text(at: source) ?? "").map(\.text)
        let phrase = selection.phrase(words)
        List {
            Section(Passage.reference(source)) {
                Text(selection.first == nil ? "Tap the first word of a phrase." : "Tap the last word, or keep this single word.")
                    .font(.callout).foregroundStyle(.secondary)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: size.isAccessibilitySize ? 150 : 96))]) {
                    ForEach(words.indices, id: \.self) { i in
                        let chosen = selection.span?.contains(i) == true
                        Button { selection.tap(i) } label: {
                            Text(verbatim: words[i])
                                .font(.custom("ScheherazadeNew-Regular", size: 25, relativeTo: .body))
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, minHeight: 48)
                                .background(chosen ? Color.accentColor.opacity(0.2) : Color.secondary.opacity(0.08),
                                            in: RoundedRectangle(cornerRadius: 10))
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(chosen ? .isSelected : [])
                        .accessibilityHint("Word \(i + 1)")
                    }
                }.environment(\.layoutDirection, .rightToLeft)
            }
            if !phrase.isEmpty {
                Section {
                    Text(verbatim: phrase).font(.custom("ScheherazadeNew-Regular", size: 26, relativeTo: .body))
                        .frame(maxWidth: .infinity, alignment: .trailing)
                    PositionPicker(position: $position)
                    Button("Clear selection") { selection = PhraseSelection() }
                } footer: { Text("Same base letters, ignoring marks. Counts include this ayah if it matches.") }
                if let result {
                    if result.hits.isEmpty {
                        Text("No matches at this position.")
                    } else {
                        ConcordanceResults(result: result, selected: $selected)
                    }
                } else {
                    ProgressView("Finding occurrences…")
                }
            }
        }
        .navigationTitle("Find a phrase")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: position.rawValue + phrase) {
            result = nil
            selected = nil
            guard !phrase.isEmpty else { return }
            let matches = await WarshLookup.shared.results(for: phrase, sameLetters: true, position: position)
            if !Task.isCancelled { result = matches }
        }
    }
}
