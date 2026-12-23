import SwiftUI

struct QuranLibrary: View {
    @EnvironmentObject private var store: ReviewStore
    @State private var query = ""

    @State private var results: [Int] = []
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
                    PageLibrary()
                } label: {
                    Label("Find a mushaf page", systemImage: "book.closed")
                }
            }
            if !matches.isEmpty || (completedQuery == query && results.isEmpty) {
                Section("Moroccan Warsh · ورش عن نافع") {
                    if matches.isEmpty && completedQuery == query && results.isEmpty {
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
            if !query.isEmpty && completedQuery != query {
                ProgressView("Searching offline…")
            } else if !query.isEmpty && !results.isEmpty {
                Section("Ayat · " + String(results.count)) {
                    VerseResults(ids: results)
                }
            }
        }
        .navigationTitle("Quran")
        .searchable(text: $query, prompt: "Surah, Arabic words or 2:1")
        .task(id: query) {
            let input = query
            guard input.contains(":") || !RecitationTracker.normalize(input).isEmpty else {
                results = []
                completedQuery = input
                return
            }
            do { try await Task.sleep(nanoseconds: 160_000_000) } catch { return }
            let found = await WarshLookup.shared.results(for: input)
            guard !Task.isCancelled, input == query else { return }
            results = found
            completedQuery = input
        }
    }
}

private struct VerseResults: View {
    let ids: [Int]
    var body: some View {
        ForEach(ids, id: \.self) { id in
            NavigationLink {
                QuranReader(surah: Passage.surah(id), start: id)
            } label: {
                VStack(alignment: .leading, spacing: 6) {
                    Text("\(Passage.reference(id)) · p. \(MuhammadiPages.page(containing: id))")
                        .font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                    if let corpus = WarshText.bundled {
                        Text(verbatim: corpus.text(at: id))
                            .font(.custom("ScheherazadeNew-Regular", size: 24, relativeTo: .body))
                            .lineLimit(3).frame(maxWidth: .infinity, alignment: .trailing)
                    }
                }.padding(.vertical, 4)
            }
        }
    }
}

private struct SharedWording: View {
    let source: Int
    @State private var matches: [Int]?
    var body: some View {
        List {
            Section(Passage.reference(source)) {
                if let corpus = WarshText.bundled {
                    Text(verbatim: corpus.text(at: source))
                        .font(.custom("ScheherazadeNew-Regular", size: 26, relativeTo: .body))
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
                Text("Matches share at least three consecutive words after spelling normalization. The longest matches appear first.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            if let matches {
                if matches.isEmpty { Text("No other ayah shares a phrase of this length.") }
                VerseResults(ids: matches)
            } else {
                ProgressView("Comparing ayat…")
            }
        }
        .navigationTitle("Shared wording")
        .task { matches = await WarshLookup.shared.results(for: "", relatedTo: source) }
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
