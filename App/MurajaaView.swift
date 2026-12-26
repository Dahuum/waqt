import WidgetKit
import SwiftUI

@MainActor
final class ReviewStore: ObservableObject {
    @Published private(set) var plan = MurajaaPlan()
    @Published var failure: String?
    @Published private(set) var loaded = false
    private let file = PlanFile(folder: FileManager.default.urls(for: .applicationSupportDirectory,
                                                                   in: .userDomainMask)[0]
        .appendingPathComponent("Murajaa", isDirectory: true))

    init() { load() }

    var recoveryURL: URL { file.folder.appendingPathComponent("previous-progress.json") }
    var hasRecovery: Bool { FileManager.default.fileExists(atPath: recoveryURL.path) }

    func restoreProgress(_ progress: Data) throws {
        guard loaded else { throw MurajaaPlan.BackupError.invalidProgress }
        let candidate = try plan.previewRestore(progress, format: 1)
        try plan.backupProgress().write(to: recoveryURL, options: [.atomic, .completeFileProtection])
        try file.save(candidate)
        plan = candidate
        refreshCard()
    }

    func refreshCard() {
        if loaded { AdaptiveReminders.update(plan) }
        let enabled = UserDefaults.standard.bool(forKey: "review.showCard")
        let focus = UserDefaults.standard.integer(forKey: "review.focus")
        let now = Date()
        var card: ReviewCard?
        if loaded && enabled {
            let next = plan.next(at: now, focus: focus)
            let paused = plan.bookmarks[next.id] != nil
            let done = !paused && plan.completed(on: now)
            card = ReviewCard(day: Calendar.current.startOfDay(for: now),
                              title: done ? String(localized: "Review complete") : next.range,
                              detail: done ? String(localized: "Open Today") : paused ? "Resume · Hizb \(next.hizb)" : next.location,
                              firmInHizb: plan.firmInHizb(next.hizb), hizb: next.hizb)
        }
        if SharedStore.shared.setReviewCard(card) {
            WidgetCenter.shared.reloadTimelines(ofKind: ReviewCard.kind)
        }
    }

    func load() {
        do {
            plan = try file.load()
            try file.save(plan)
            loaded = true
            refreshCard()
        } catch {
            failure = "Couldn’t open your review plan. Your saved file has been left in place."
        }
    }

    @discardableResult
    func update(_ change: (inout MurajaaPlan) -> Void) -> Bool {
        guard loaded else { return false }
        var copy = plan
        change(&copy)
        do {
            try file.save(copy)
            plan = copy
            refreshCard()
            AccountCenter.shared.schedule(self)
            return true
        } catch {
            failure = "Couldn’t save this change. Check available storage and try again."
            return false
        }
    }
}

struct MurajaaRoot: View {
    @StateObject private var store = ReviewStore()
    @State private var tab = 0
    @State private var todayPath = NavigationPath()
    @ObservedObject private var inbox = ReminderInbox.shared
    private enum ReaderDestination: Hashable {
        case surah(Int)
        case bookmark(Int)
        case cue(Int)
        #if targetEnvironment(simulator)
        case comparison, letters
        #endif
    }
    @State private var readerPath: [ReaderDestination] = []

    #if targetEnvironment(simulator)
    // Start a clean simulator on a real screen without opening a URL through
    // SpringBoard, which displays a confirmation dialog over the screenshot.
    private let capture = ProcessInfo.processInfo.environment["AWDAH_CAPTURE"]
    init() {
        switch capture {
        case "Compare":
            _tab = State(initialValue: 3)
            _readerPath = State(initialValue: [.comparison])
        case "Letters":
            _tab = State(initialValue: 3)
            _readerPath = State(initialValue: [.letters])
        case "Library": _tab = State(initialValue: 3)
        case "Reader":
            _tab = State(initialValue: 3)
            _readerPath = State(initialValue: [.surah(0)])
        case "Map": _tab = State(initialValue: 1)
        default: break
        }
    }
    #endif

    var body: some View {
        TabView(selection: $tab) {
            NavigationStack(path: $todayPath) {
                if store.loaded {
                    ReviewToday()
                        .navigationDestination(for: ReminderRoute.self) { destination in
                            switch destination {
                            case .practice(let passage): Recitation(passage: passage)
                            case .listener: ListenerList()
                            }
                        }
                        #if targetEnvironment(simulator)
                        .navigationDestination(isPresented: .constant(capture == "Account")) {
                            if let cloud = AwdahCloud.configured { BackupAccountView(cloud: cloud) }
                        }
                        .navigationDestination(isPresented: .constant(capture == "Widgets" || capture == "LockWidgets")) {
                            WidgetGallery(lock: capture == "LockWidgets")
                        }
                        #endif
                } else {
                    Button("Retry opening plan") { store.load() }
                }
            }
            .tabItem { Label("Today", systemImage: "book") }.tag(0)
            NavigationStack {
                if store.loaded { QuranMap() }
                else { Button("Retry opening plan") { store.load() } }
            }
            .tabItem { Label("My Quran", systemImage: "square.grid.3x3") }.tag(1)
            NavigationStack(path: $readerPath) {
                Group {
                    if store.loaded { QuranLibrary() }
                    else { Button("Retry opening plan") { store.load() } }
                }
                .navigationDestination(for: ReaderDestination.self) { route in
                    switch route {
                    case .surah(let surah): QuranReader(surah: surah)
                    case .bookmark(let id): QuranReader(surah: Passage.surah(id), start: id)
                    case .cue(let id): QuranReader(cue: id)
                    #if targetEnvironment(simulator)
                    case .comparison:
                        PairScreen(a: WarshIndex.reference("53:54")!, b: WarshIndex.reference("55:11")!)
                    case .letters: LetterExplorer()
                    #endif
                    }
                }
            }
            .tabItem { Label("Read", systemImage: "text.book.closed") }.tag(3)
            ContentView()
                .tabItem { Label("Salat", systemImage: "moon.stars") }.tag(2)
        }
        #if targetEnvironment(simulator)
        .fullScreenCover(isPresented: .constant(capture == "Live")) {
            if let corpus = WarshText.bundled {
                LiveRecitation(passage: Passage(id: 1), start: 1, corpus: corpus)
            }
        }
        .onAppear {
            guard let capture else { return }
            if capture == "ReviewAlert" { inbox.pending = "review" }
            if capture == "ListenerAlert" { inbox.pending = "listener" }
            let ready = FileManager.default.temporaryDirectory.appendingPathComponent("awdah-ready")
            try? Data(capture.utf8).write(to: ready, options: .atomic)
        }
        #endif
        .environmentObject(store)
        .onAppear { AccountCenter.shared.resume(store) }
        .task(id: inbox.pending) {
            guard let kind = inbox.pending, store.loaded else { return }
            inbox.pending = nil
            tab = 0
            var path = NavigationPath()
            if kind == "listener" {
                path.append(ReminderRoute.listener)
            } else {
                let focus = UserDefaults.standard.integer(forKey: "review.focus")
                let passage = store.plan.reminderPassage(evening: kind == "evening", now: Date(), focus: focus)
                path.append(ReminderRoute.practice(passage))
            }
            todayPath = path
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            AccountCenter.shared.resume(store)
            store.refreshCard()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            store.refreshCard()
        }
        .onOpenURL { url in
            switch (url.scheme, url.host) {
            case ("salatwidget", "prayers"): tab = 2
            case ("awdah", "auth"):
                AccountCenter.shared.receive(url, store: store)
            case ("awdah", "today"): tab = 0
            case ("awdah", "map"): tab = 1
            case ("awdah", "bookmark"):
                guard store.loaded else { return }
                if let saved = store.plan.readingPlace, (1...6214).contains(saved) {
                    readerPath = [.bookmark(saved)]
                } else { readerPath = [] }
                tab = 3
            case ("awdah", "cue"):
                guard store.loaded, url.pathComponents.count == 2,
                      let id = Int(url.lastPathComponent), (1...6214).contains(id) else { return }
                readerPath = [.cue(id)]
                tab = 3
            case ("awdah", "read"):
                guard store.loaded else { return }
                if url.path.isEmpty || url.path == "/" {
                    readerPath = []
                } else if url.pathComponents.count == 2, let number = Int(url.lastPathComponent),
                          (1...MushafIndex.surahs.count).contains(number) {
                    readerPath = [.surah(number - 1)]
                } else { return }
                tab = 3
            default: break
            }
        }
        .alert("Review plan", isPresented: Binding(
            get: { store.failure != nil }, set: { if !$0 { store.failure = nil } }
        )) { Button("OK") {} } message: { Text(store.failure ?? "") }
    }
}

private extension View {
    @ViewBuilder
    func primaryRecitationStyle() -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            self.buttonStyle(.glassProminent)
        } else {
            self.buttonStyle(.borderedProminent)
        }
        #else
        self.buttonStyle(.borderedProminent)
        #endif
    }
}

private struct ReviewToday: View {
    @EnvironmentObject var store: ReviewStore
    private var plan: MurajaaPlan { store.plan }
    @AppStorage("review.focus") private var focus = 0
    @AppStorage("review.showCard") private var showCard = false

    private func heading(paused: Bool, done: Bool) -> String {
        if paused { return "Continue your recitation" }
        if done { return "Today’s review is complete" }
        if plan.reviews.count == 480 && plan.reviews.values.allSatisfy({ $0.grade == .firm }) {
            return "Keep it fresh"
        }
        return "Today’s thumn"
    }

    var body: some View {
        TimelineView(.everyMinute) { context in
            let next = plan.next(at: context.date, focus: focus)
            let paused = plan.bookmarks[next.id] != nil
            let done = plan.completed(on: context.date) && !paused
            List {
                Section {
                    VStack(alignment: .leading, spacing: 14) {
                        Label(LocalizedStringKey(heading(paused: paused, done: done)), systemImage: done ? "checkmark.circle" : "book")
                            .font(.headline).foregroundStyle(.tint)
                        if done {
                            Text("You can stop here. Tomorrow brings one passage, even after a break.")
                                .foregroundStyle(.secondary)
                        }
                        PassageTitle(passage: next)
                        if let verse = plan.bookmarks[next.id] {
                            Text("Resume at \(Passage.reference(verse))")
                        } else if let trouble = plan.reviews[next.id]?.difficulty {
                            Text("Give \(Passage.reference(trouble)) another try. Then recite the whole thumn.")
                        } else if (plan.reviews[next.id]?.grade ?? plan.samples[next.id]) == .rusty {
                            Text("You marked this passage rusty. Try it again from memory.")
                        }
                        NavigationLink {
                            Recitation(passage: next)
                        } label: {
                            Text(LocalizedStringKey(paused ? "Resume" : done ? "Recite another" : "Start reciting"))
                                .font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
                        }
                        .primaryRecitationStyle().buttonBorderShape(.capsule)
                    }.padding(.vertical, 8)
                } footer: {
                    Text("Moroccan Warsh · Choose another thumn in My Quran or open Read to find a surah.")
                }

                SavedPairs()
                if plan.nextSpot != nil {
                    Section("Find your starting points") {
                        NavigationLink {
                            SpotCheck()
                        } label: {
                            VStack(alignment: .leading, spacing: 7) {
                                Text("Quick check · \(plan.spotsDone) of 60")
                                ProgressView(value: Double(plan.spotsDone), total: 60)
                                Text("One spot per hizb. Stop whenever you like.")
                                    .font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                Section {
                    NavigationLink {
                        RecoveryOverview(now: context.date, focus: focus)
                    } label: {
                        Label("Recovery overview", systemImage: "chart.bar.fill")
                    }
                    Picker("Focus", selection: $focus) {
                        Text("All 30 juz").tag(0)
                        ForEach(1...30, id: \.self) { juz in
                            Text("Juz \(juz) · \(plan.firmCount(in: juz))/16 firm").tag(juz)
                        }
                    }
                    .onChange(of: focus) { _ in store.refreshCard() }
                    Toggle("Show passage on widget", isOn: $showCard)
                        .onChange(of: showCard) { _ in store.refreshCard() }
                } header: {
                    Text("My daily plan")
                } footer: {
                    Text("Focus changes suggestions only. Your bookmarks stay saved. The Daily review widget opens Today. Turn on passage details to show your review and hizb progress on the Home Screen.")
                }
                Section {
                    if let cloud = AwdahCloud.configured {
                        NavigationLink { BackupAccountView(cloud: cloud) } label: {
                            Label("Account and sync", systemImage: "person.crop.circle")
                        }
                    }
                    NavigationLink { ReviewReminders() } label: {
                        Label("My reminders", systemImage: "bell.badge")
                    }
                    NavigationLink { WidgetGallery() } label: {
                        Label("Browse widgets", systemImage: "square.grid.2x2")
                    }
                }
                Section("After reciting") {
                    NavigationLink { VoiceLibrary() } label: {
                        Label("My recordings", systemImage: "waveform")
                    }
                    NavigationLink { PrayerJournal() } label: {
                        Label("After prayer", systemImage: "moon")
                    }
                    NavigationLink { ListenerList() } label: {
                        Label("Weekly listener", systemImage: "person.2")
                        Spacer()
                        Text("\(plan.heard.count)/30").foregroundStyle(.secondary)
                    }
                }
            }
        }
        .navigationTitle("Awdah")
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                NavigationLink { WidgetGallery() } label: {
                    Label("Widgets", systemImage: "square.grid.2x2")
                }
            }
            ToolbarItem(placement: .navigationBarTrailing) {
                NavigationLink { ReviewGuide() } label: {
                    Label("How it works", systemImage: "info.circle")
                }
            }
        }
    }
}

private struct PassageTitle: View {
    let passage: Passage
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(MushafIndex.arabic[Passage.surah(passage.first)])
                .font(.largeTitle).frame(maxWidth: .infinity, alignment: .trailing)
            Text(passage.range).font(.title2.bold())
            Text("Juz \(passage.juz) · Hizb \(passage.hizb) · Thumn \(passage.position)").font(.subheadline).foregroundStyle(.secondary)
            if passage.startsMidAyah { Text("Begin at the thumn mark inside the first ayah.").font(.callout) }
            if passage.endsMidAyah { Text("Stop at the thumn mark inside the last ayah.").font(.callout) }
        }
    }
}

private struct SpotCheck: View {
    @EnvironmentObject var store: ReviewStore
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        List {
            if let p = store.plan.nextSpot {
                Section("Hizb \(p.hizb) of 60") {
                    Text("Recite from the start of this thumn for a few ayat, then check your mushaf.")
                    PassageTitle(passage: p)
                    NavigationLink("Check in the reader") { QuranReader(passage: p) }
                }
                Section {
                    ForEach(Recall.allCases, id: \.self) { grade in
                        Button(LocalizedStringKey(grade.rawValue)) {
                            if store.update({ $0.sample(p, grade: grade) }),
                               store.plan.spotsDone.isMultiple(of: 20) { dismiss() }
                        }
                    }
                } header: { Text("How did that spot feel?") }
                footer: { Text("A check helps pick your next review. Only a full thumn counts toward your juz.") }
            } else {
                Text("You’ve checked all 60 hizb.")
            }
        }
        .navigationTitle("Quick check")
        .toolbar { Button("Pause") { dismiss() } }
    }
}

private struct Recitation: View {
    @EnvironmentObject var store: ReviewStore
    @Environment(\.dismiss) private var dismiss
    let passage: Passage
    var prayerMode = false
    @State private var prayer = "Sunnah"
    @State private var selectedVerse: Int?
    private struct LiveStart: Identifiable {
        let id: Int  // Freeze the selected ayah for the lifetime of this cover.
        let corpus: WarshText
    }
    @State private var live: LiveStart?

    var body: some View {
        let previous = store.plan.reviews[passage.id]
        let verse = selectedVerse ?? store.plan.bookmarks[passage.id] ?? passage.first
        List {
            Section {
                PassageTitle(passage: passage)
                if prayerMode {
                    Picker("Prayer", selection: $prayer) {
                        ForEach(["Sunnah", "Night prayer", "Other"], id: \.self) { Text($0) }
                    }
                } else {
                    if let resume = store.plan.bookmarks[passage.id] {
                        Text("Resume at \(Passage.reference(resume))").bold()
                    }
                    if let trouble = previous?.difficulty {
                        if WarshText.bundled != nil {
                            NavigationLink {
                                QuranReader(passage: passage, start: trouble, voicePractice: true)
                            } label: {
                                Label("Practice from \(Passage.reference(trouble))", systemImage: "repeat")
                            }
                        } else {
                            Text("Last difficult ayah · \(Passage.reference(trouble))")
                        }
                    }
                }
            }
            if !prayerMode {
                if let corpus = WarshText.bundled {
                    Section {
                        Button { live = LiveStart(id: verse, corpus: corpus) } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "waveform")
                                Text("Live recitation")
                            }
                            .font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 56)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(LiveStartStyle())
                        .accessibilityHint("Opens full-screen practice at \(Passage.reference(verse))")
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                    }
                }
                Section {
                    NavigationLink {
                        QuranReader(passage: passage, start: verse, voicePractice: true)
                    } label: {
                        Label("Practice with hidden ayat", systemImage: "eye.slash")
                    }
                } footer: {
                    Text("Try from memory, then tap to check. Mark Firm once you can recite the whole thumn cleanly.")
                }
            }
            if !prayerMode, let checks = store.plan.liveChecks?[passage.id], !checks.isEmpty {
                Section {
                    ForEach(checks, id: \.self) { id in
                        Button(Passage.reference(id)) {
                            if let corpus = WarshText.bundled { live = LiveStart(id: id, corpus: corpus) }
                        }
                    }
                } header: { Text("Hints and possible gaps") }
                footer: { Text("Tap to retry. Mark the full thumn Firm to clear these reminders.") }
            }
            Section {
                Picker("Ayah", selection: $selectedVerse) {
                    Text("Choose…").tag(nil as Int?)
                    ForEach(Array(passage.first...passage.last), id: \.self) { v in
                        Text(Passage.reference(v)).tag(Optional(v))
                    }
                }
                if !prayerMode {
                    Button(selectedVerse == nil ? "Pause at \(Passage.reference(verse))" : "Save my place and pause") {
                        if store.update({ $0.resume(passage, at: verse) }) { dismiss() }
                    }
                }
            } header: { Text(prayerMode ? "Difficult ayah, if any" : "Resume here or mark a difficult ayah") }
            Section {
                ForEach(Recall.allCases, id: \.self) { grade in
                    Button(LocalizedStringKey(prayerMode ? grade.prayerLabel : grade.rawValue)) {
                        if store.update({ $0.grade(passage, grade, at: Date(), difficulty: selectedVerse,
                                                   prayer: prayerMode ? prayer : nil) }) {
                            dismiss()
                        }
                    }
                }
            } header: { Text(prayerMode ? "How did the full thumn go?" : "Rate this thumn") }
        }
        .fullScreenCover(item: $live) { session in
            LiveRecitation(passage: passage, start: session.id, corpus: session.corpus)
        }
        .navigationTitle(prayerMode ? "After prayer" : "Recite")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct QuranMap: View {
    @EnvironmentObject var store: ReviewStore
    var body: some View {
        List {
            Section {
                Text("\(store.plan.heard.count) of 30 juz restored").font(.title2.bold())
                Text("Each row has two hizb. Each dot is one thumn. Faded marks are spot checks. Green checks mean a listener heard the full juz.")
                    .font(.subheadline).foregroundStyle(.secondary)
                HStack {
                    ForEach(Recall.allCases, id: \.self) { grade in
                        Label(LocalizedStringKey(grade.rawValue), systemImage: grade.symbol)
                            .foregroundStyle(grade.color)
                    }
                }.font(.caption)
            }
            ForEach(1...30, id: \.self) { juz in
                NavigationLink {
                    JuzDetail(juz: juz)
                } label: {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("Juz \(juz)").bold()
                            if store.plan.heard[juz] != nil {
                                Image(systemName: "checkmark.seal.fill").foregroundStyle(.green)
                                    .accessibilityLabel("Heard by a listener")
                            }
                            Spacer()
                            Text("\(store.plan.firmCount(in: juz))/16 firm").foregroundStyle(.secondary)
                        }
                        ForEach([juz * 2 - 1, juz * 2], id: \.self) { hizb in
                            HStack {
                                Text("Hizb \(hizb)").frame(minWidth: 55, alignment: .leading)
                                ForEach(1...8, id: \.self) { position in
                                    let id = (hizb - 1) * 8 + position
                                    let grade = store.plan.reviews[id]?.grade ?? store.plan.samples[id]
                                    let sample = grade != nil && store.plan.reviews[id] == nil
                                    Image(systemName: grade?.symbol ?? "circle")
                                        .foregroundStyle(grade?.color ?? .secondary)
                                        .opacity(sample ? 0.55 : 1)
                                        .frame(maxWidth: .infinity)
                                        .accessibilityLabel("Thumn \(position), \(sample ? "spot check" : ""), \(grade?.rawValue ?? "unreviewed")")
                                }
                            }.font(.caption)
                        }
                    }.padding(.vertical, 6)
                }
            }
        }.navigationTitle("My Quran")
    }
}

private extension Recall {
    var symbol: String {
        switch self {
        case .firm: return "circle.fill"
        case .rusty: return "circle.lefthalf.filled"
        case .notYet: return "circle.dotted"
        }
    }
    var color: Color {
        switch self {
        case .firm: return .teal
        case .rusty: return .orange
        case .notYet: return .secondary
        }
    }
}

private struct JuzDetail: View {
    @EnvironmentObject var store: ReviewStore
    let juz: Int
    @State private var confirming = false
    var body: some View {
        List {
            Section {
                if let date = store.plan.heard[juz] {
                    Label("Heard on \(date.formatted(date: .abbreviated, time: .omitted))",
                          systemImage: "checkmark.seal.fill").foregroundStyle(.green)
                } else if store.plan.firmCount(in: juz) == 16 {
                    Button("Pass to your listener") { confirming = true }
                } else {
                    Text("\(store.plan.firmCount(in: juz)) of 16 firm · Your listener can confirm once all 16 are firm.")
                }
            }
            ForEach([juz * 2 - 1, juz * 2], id: \.self) { hizb in
                Section("Hizb \(hizb)") {
                    ForEach(Passage.all.filter { $0.hizb == hizb }) { p in
                        NavigationLink { Recitation(passage: p) } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("\(p.position). \(p.range)")
                                Group {
                                    if let verse = store.plan.bookmarks[p.id] {
                                        Text("Resume at \(Passage.reference(verse))")
                                    } else if let review = store.plan.reviews[p.id] {
                                        Label(LocalizedStringKey(review.grade.rawValue), systemImage: review.grade.symbol)
                                    } else if let sample = store.plan.samples[p.id] {
                                        Text("Spot check · \(sample.rawValue)")
                                    } else { Text("Unreviewed") }
                                }.font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("Juz \(juz)")
        .confirmationDialog("Listener · Did you hear all of Juz \(juz) recited cleanly?",
                            isPresented: $confirming, titleVisibility: .visible) {
            Button("Yes, I heard the full juz") {
                store.update { $0.confirmListener(juz: juz, at: Date()) }
            }
            Button("Needs more review", role: .cancel) {}
        }
    }
}

private struct ListenerList: View {
    @EnvironmentObject var store: ReviewStore
    var body: some View {
        List {
            Text("Once a week, recite to someone you trust. Mark any difficult thumn together. When the full juz is ready, hand them your phone to confirm.")
            ForEach(1...30, id: \.self) { juz in
                NavigationLink { JuzDetail(juz: juz) } label: {
                    Text("Juz \(juz)")
                    Spacer()
                    if store.plan.heard[juz] != nil {
                        Label("Heard", systemImage: "checkmark.seal.fill").foregroundStyle(.green)
                    } else {
                        let count = store.plan.firmCount(in: juz)
                        Text(count == 16 ? "Ready" : "\(count)/16 firm").foregroundStyle(.secondary)
                    }
                }
            }
        }.navigationTitle("Weekly listener")
    }
}

private struct PrayerJournal: View {
    @EnvironmentObject var store: ReviewStore
    var body: some View {
        let firm = Passage.all.filter { store.plan.reviews[$0.id]?.grade == .firm }
        List {
            Section("Log a full thumn after prayer") {
                if firm.isEmpty {
                    Text("Once you mark a thumn firm, you can log how it went here after prayer.")
                }
                ForEach(firm) { p in
                    NavigationLink { Recitation(passage: p, prayerMode: true) } label: {
                        VStack(alignment: .leading) {
                            Text(p.range)
                            Text(p.location).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            Section("History") {
                ForEach(store.plan.prayers.reversed()) { log in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(Passage(id: log.passage).range)
                        Text("\(log.prayer) · \(log.review.grade.prayerLabel)")
                        if let v = log.review.difficulty { Text(Passage.reference(v)) }
                        Text(log.review.date, style: .date).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }.navigationTitle("After prayer")
    }
}

private struct ReviewGuide: View {
    var body: some View {
        List {
            Section("Your first two weeks") {
                Text("Days 1–3 · Try 20 quick checks a day, one per hizb across the Quran. You can also go straight to the passage you know best.")
                Text("Days 4–14 · Try one thumn each day. Pause at any ayah. Rusty passages come first. Missed days add nothing to tomorrow.")
                Text("Each week · Recite to a friend, family member or teacher. A listener’s confirmation stays in your history even if you revisit a difficult section later.")
            }
            AwdahSupport()
            Section("Live recitation") {
                Text("Recognition runs on your device. Tap the bulb for a hint. Check gold words against your mushaf. Tracking may miss a word or mishear a correct recitation. Only you and your listener grade your hifz.")
                Link("Quran ASR Tiny · Abdou (MIT)", destination: URL(string: "https://huggingface.co/Abdou/quran-asr-tiny")!)
                Text("Powered by sherpa-onnx and ONNX Runtime.")
            }
            Section("Moroccan Warsh") {
                Text("Verse text preserved, with names, page references and thumn boundaries adapted from the Moroccan Muhammadi dataset v1.0.0, © 2026 Noureddine El-Ahmadi. This reader reflows the text. Check against your printed copy.")
                Text("Scheherazade New © 1994–2026 SIL Global. SIL Open Font License 1.1.")
                Link("Source data", destination: URL(string: "https://github.com/smartmaker-devs/nuralhifz-data")!)
                Link("CC BY 4.0", destination: URL(string: "https://creativecommons.org/licenses/by/4.0/")!)
            }
        }.navigationTitle("How it works")
    }
}


private struct RecoveryOverview: View {
    @EnvironmentObject private var store: ReviewStore
    private var plan: MurajaaPlan { store.plan }
    let now: Date
    let focus: Int
    var body: some View {
        let firm = plan.reviews.values.filter { $0.grade == .firm }.count
        List {
            Section("Last seven days") {
                let week = plan.weekSnapshot(at: now)
                LabeledContent("Distinct thumns reviewed", value: String(week.passages))
                LabeledContent("Now firm", value: String(week.firm))
                LabeledContent("Listener confirmations", value: String(week.heard))
            }
            Section("All 60 hizb") {
                ProgressView(value: Double(firm), total: 480) {
                    Text("\(firm) of 480 thumns firm")
                }.tint(.teal)
                LabeledContent("Listener confirmations", value: "\(plan.heard.count) / 30")
            }
            if let next = plan.maintenance(at: now, focus: focus).first {
                Section {
                    NavigationLink { Recitation(passage: next) } label: {
                        PassageTitle(passage: next)
                    }
                } header: { Text("Optional refresher") } footer: {
                    Text("Revisit one firm passage after a week, or two weeks for a juz heard by your listener. Your focus applies here too.")
                }
            }
            Section("Firm thumns by hizb") {
                ForEach(1...60, id: \.self) { h in
                    DisclosureGroup {
                        ForEach(((h - 1) * 8 + 1)..<(h * 8 + 1), id: \.self) { id in
                            let p = Passage(id: id)
                            NavigationLink { Recitation(passage: p) } label: {
                                VStack(alignment: .leading) {
                                    Text(p.range)
                                    Text(LocalizedStringKey(plan.reviews[id]?.grade.rawValue ?? "Unreviewed"))
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    } label: {
                        LabeledContent("Hizb \(h)", value: "\(plan.firmInHizb(h)) / 8")
                    }
                }
            }
        }.navigationTitle("Recovery overview")
    }
}
