import Foundation

enum Recall: String, Codable, CaseIterable {
    case firm = "Firm"
    case rusty = "Rusty"
    case notYet = "Not yet"

    var prayerLabel: String {
        switch self {
        case .firm: return "Smooth"
        case .rusty: return "I stumbled"
        case .notYet: return "I got stuck"
        }
    }
}

struct MurajaaPlan: Codable {
    struct Review: Codable {
        let grade: Recall
        let date: Date
        let difficulty: Int?
    }

    struct PrayerLog: Codable, Identifiable {
        let id: UUID
        let passage: Passage.ID
        let prayer: String
        let review: Review
    }

    // One random thumn per hizb. A single spot check never certifies a whole passage.
    private(set) var spots = (0..<60).map { $0 * 8 + Int.random(in: 1...8) }
    private(set) var samples: [Int: Recall] = [:]
    private(set) var reviews: [Int: Review] = [:]
    private(set) var heard: [Int: Date] = [:]
    private(set) var prayers: [PrayerLog] = []
    private(set) var bookmarks: [Int: Int] = [:]
    private(set) var active: Int?
    var readingPlace: Int?
    // Optional for plans saved by 1.0. This is a rotation counter, never a streak.
    private var repeatSessions: Int?
    struct PracticePair: Codable, Identifiable {
        let first: Int
        let second: Int
        var retries: Int
        var id: String { "\(first)-\(second)" }
        var valid: Bool { first > 0 && first < second && second <= 6214 }
    }

    // Local only. Missing on 1.0 and intentionally outside the backup snapshot.
    private var pairHistory: [PracticePair]?
    var practicePairs: [PracticePair] {
        (pairHistory ?? []).filter(\.valid).sorted {
            $0.retries == $1.retries ? $0.first < $1.first : $0.retries > $1.retries
        }
    }

    mutating func savePair(_ a: Int, _ b: Int, retry: Bool = false) {
        var pair = PracticePair(first: min(a,b), second: max(a,b), retries: retry ? 1 : 0)
        guard pair.valid else { return }
        var pairs = practicePairs
        if let i = pairs.firstIndex(where: { $0.id == pair.id }) {
            pair.retries += pairs.remove(at: i).retries
        }
        pairHistory = pairs + [pair]
    }

    mutating func removePair(_ a: Int, _ b: Int) {
        pairHistory = practicePairs.filter { $0.first != min(a,b) || $0.second != max(a,b) }
    }

    private(set) var liveChecks: [Int: [Int]]?

    mutating func noteChecks(_ verses: [Int], for passage: Passage) {
        let valid = verses.filter { (passage.first...passage.last).contains($0) }
        guard !valid.isEmpty else { return }
        var saved = liveChecks ?? [:]
        saved[passage.id] = Set((saved[passage.id] ?? []) + valid).sorted()
        liveChecks = saved
    }

    var nextSpot: Passage? {
        spots.first { samples[$0] == nil && reviews[$0] == nil }.map(Passage.init)
    }

    var spotsDone: Int {
        spots.filter { samples[$0] != nil || reviews[$0] != nil }.count
    }

    mutating func sample(_ passage: Passage, grade: Recall) {
        samples[passage.id] = grade
    }

    func firmCount(in juz: Int) -> Int {
        ((juz - 1) * 16 + 1 ... juz * 16).filter { reviews[$0]?.grade == .firm }.count
    }

    mutating func confirmListener(juz: Int, at date: Date) {
        guard firmCount(in: juz) == 16 else { return }
        heard[juz] = date
    }

    mutating func resume(_ passage: Passage, at verse: Int) {
        guard (passage.first...passage.last).contains(verse) else { return }
        bookmarks[passage.id] = verse
        active = passage.id
    }

    mutating func grade(_ passage: Passage, _ grade: Recall, at date: Date,
                        difficulty: Int? = nil, prayer: String? = nil) {
        let review = Review(grade: grade, date: date, difficulty: grade == .firm ? nil : difficulty)
        if let prayer {
            guard reviews[passage.id]?.grade == .firm else { return }
            prayers.append(PrayerLog(id: UUID(), passage: passage.id, prayer: prayer, review: review))
        } else {
            repeatSessions = reviews[passage.id] == nil ? 0 : min(2, (repeatSessions ?? 0) + 1)
            if grade == .firm { liveChecks?[passage.id] = nil }
            bookmarks[passage.id] = nil
            if active == passage.id { active = nil }
        }
        reviews[passage.id] = review
    }

    func firmInHizb(_ hizb: Int) -> Int {
        guard (1...60).contains(hizb) else { return 0 }
        return ((hizb - 1) * 8 + 1 ... hizb * 8).filter { reviews[$0]?.grade == .firm }.count
    }

    // Independent of the suggested sitting. Maintenance is optional during recovery.
    func maintenance(at now: Date, calendar: Calendar = .current, focus: Int = 0) -> [Passage] {
        let today = calendar.startOfDay(for: now)
        return Passage.all.filter { p in
            guard !(1...30).contains(focus) || p.juz == focus,
                  let review = reviews[p.id], review.grade == .firm,
                  bookmarks[p.id] == nil else { return false }
            let days = heard[p.juz] == nil ? 7 : 14
            guard let due = calendar.date(byAdding: .day, value: days,
                                          to: calendar.startOfDay(for: review.date)) else { return false }
            return due <= today
        }.sorted { (reviews[$0.id]!.date, $0.id) < (reviews[$1.id]!.date, $1.id) }
    }

    // Limit adaptive alerts to 21 slots alongside 25 prayer and 14 other review requests.
    func reminderDates(now: Date, days: Set<Int>, minutes: Int, calendar: Calendar = .current) -> [Date] {
        guard (0..<1440).contains(minutes) else { return [] }
        let start = calendar.startOfDay(for: now)
        let skip = completed(on: now, calendar: calendar)
        return (0..<21).compactMap { offset -> Date? in
            guard offset != 0 || !skip,
                  let day = calendar.date(byAdding: .day, value: offset, to: start),
                  days.contains(calendar.component(.weekday, from: day)),
                  let time = calendar.date(bySettingHour: minutes / 60, minute: minutes % 60,
                                           second: 0, of: day),
                  time > now, calendar.isDate(day, inSameDayAs: time) else { return nil }
            return time
        }
    }

    /// A reminder chooses its passage when opened, never from stale notification text.
    func reminderPassage(evening: Bool, now: Date, focus: Int = 0, calendar: Calendar = .current) -> Passage {
        if evening, let latest = reviews.filter({ id, review in
            review.date <= now && calendar.isDate(review.date, inSameDayAs: now)
                && (!(1...30).contains(focus) || Passage(id: id).juz == focus)
        }).max(by: { ($0.value.date, $0.key) < ($1.value.date, $1.key) }) {
            return Passage(id: latest.key)
        }
        return next(at: now, calendar: calendar, focus: focus)
    }

    func weekSnapshot(at now: Date, calendar: Calendar = .current) -> (passages: Int, firm: Int, heard: Int) {
        let today = calendar.startOfDay(for: now)
        let start = calendar.date(byAdding: .day, value: -6, to: today) ?? today
        let recent = reviews.values.filter { (start...now).contains($0.date) }
        return (recent.count, recent.filter { $0.grade == .firm }.count,
                heard.values.filter { (start...now).contains($0) }.count)
    }

    func completed(on date: Date, calendar: Calendar = .current) -> Bool {
        reviews.values.contains { calendar.isDate($0.date, inSameDayAs: date) }
    }

    // Pick one sitting, never a queue of daily debts. Rest unfinished attempts until
    // tomorrow when possible, then prefer rusty material. Rotate firm passages by age.
    func next(at now: Date, calendar: Calendar = .current, focus: Int = 0) -> Passage {
        let focused = (1...30).contains(focus)
        if let active, !focused || Passage(id: active).juz == focus { return Passage(id: active) }
        // Only a current prayer result can promote a passage. A later
        // practice grade supersedes it, even when the prayer log is retained.
        let prayerRetries = Set(prayers.compactMap { log -> Int? in
            guard log.review.grade == .notYet,
                  reviews[log.passage]?.date == log.review.date else { return nil }
            return log.passage
        })
        let today = calendar.startOfDay(for: now)
        let restUntil = calendar.date(byAdding: .day, value: -2, to: today) ?? today
        let candidates = focused ? Passage.all.filter { $0.juz == focus } : Passage.all
        let explore = repeatSessions == 2 && candidates.contains { reviews[$0.id] == nil }
        func priority(_ p: Passage) -> (Int, Date, Int) {
            let review = reviews[p.id]
            let date = review?.date ?? .distantPast
            let rank: Int
            if calendar.isDate(date, inSameDayAs: now) {
                rank = 6
            } else if bookmarks[p.id] != nil {
                rank = 0
            } else if explore && review != nil {
                rank = 5
            } else if review?.grade == .firm {
                rank = 5
            } else {
                switch review?.grade ?? samples[p.id] {
                case .rusty: rank = 1
                case nil: rank = 2
                case .firm: rank = 3
                case .notYet:
                    // Give hard practice attempts two rest days. Spot checks
                    // alone do not interrupt the first pass through the Quran.
                    rank = prayerRetries.contains(p.id) || (review != nil && date < restUntil) ? 1 : 4
                }
            }
            return (rank, date, p.id)
        }
        var best = candidates[0]
        var bestPriority = priority(best)
        for p in candidates.dropFirst() {
            let candidate = priority(p)
            if candidate < bestPriority {
                best = p
                bestPriority = candidate
            }
        }
        return best
    }
}

// Keep revision data in the main app's sandbox, outside the widget App Group.
struct PlanFile {
    let folder: URL

    private var file: URL { folder.appendingPathComponent("murajaa-v1.json") }

    func load() throws -> MurajaaPlan {
        guard FileManager.default.fileExists(atPath: file.path) else { return MurajaaPlan() }
        return try JSONDecoder().decode(MurajaaPlan.self, from: Data(contentsOf: file))
    }

    func save(_ plan: MurajaaPlan) throws {
        var directory = folder
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        #if os(iOS)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try directory.setResourceValues(values)
        #endif
        try JSONEncoder().encode(plan).write(to: file, options: .atomic)
    }
}

// Format 1 of awdah_review_backups.progress. Keep this explicit so that
// additions to the local model never silently become remote data.
extension MurajaaPlan {
    private struct Snapshot: Codable {
        let spots: [Int]
        let samples: [Int: Recall]
        let reviews: [Int: Review]
        let heard: [Int: Date]
        let bookmarks: [Int: Int]
        let active: Int?
        let readingPlace: Int?
        let liveChecks: [Int: [Int]]?
    }

    enum BackupError: Error { case invalidProgress }

    func backupProgress() throws -> Data {
        let value = Snapshot(spots: spots, samples: samples, reviews: reviews, heard: heard,
                             bookmarks: bookmarks, active: active, readingPlace: readingPlace,
                             liveChecks: liveChecks)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(value)
    }

    /// Construct a candidate only. A caller must preview and confirm before saving.
    func previewRestore(_ data: Data, format: Int) throws -> MurajaaPlan {
        guard format == 1, data.count <= 1_048_576 else { throw BackupError.invalidProgress }
        let value = try JSONDecoder().decode(Snapshot.self, from: data)
        func valid(_ id: Int) -> Bool { (1...480).contains(id) }
        func contains(_ id: Int, _ verse: Int) -> Bool {
            guard valid(id) else { return false }
            let passage = Passage(id: id)
            return (passage.first...passage.last).contains(verse)
        }
        func plausible(_ date: Date) -> Bool {
            (0...253402300799).contains(date.timeIntervalSince1970)
        }
        guard value.spots.count == 60,
              value.spots.enumerated().allSatisfy({ valid($0.element) && Passage(id: $0.element).hizb == $0.offset + 1 }),
              value.samples.keys.allSatisfy(valid),
              value.heard.allSatisfy({ (1...30).contains($0.key) && plausible($0.value) }),
              value.bookmarks.allSatisfy({ contains($0.key, $0.value) }),
              value.active.map({ value.bookmarks[$0] != nil }) ?? true,
              value.readingPlace.map({ (1...6214).contains($0) }) ?? true else {
            throw BackupError.invalidProgress
        }
        for (id, review) in value.reviews {
            guard valid(id), plausible(review.date) else { throw BackupError.invalidProgress }
            if let difficulty = review.difficulty {
                guard review.grade != .firm, contains(id, difficulty) else { throw BackupError.invalidProgress }
            }
        }
        for (id, verses) in value.liveChecks ?? [:] {
            guard valid(id), verses.allSatisfy({ contains(id, $0) }),
                  verses == Set(verses).sorted() else { throw BackupError.invalidProgress }
        }
        var candidate = self
        candidate.repeatSessions = nil
        candidate.spots = value.spots
        candidate.samples = value.samples
        candidate.reviews = value.reviews
        candidate.heard = value.heard
        candidate.bookmarks = value.bookmarks
        candidate.active = value.active
        candidate.readingPlace = value.readingPlace
        candidate.liveChecks = value.liveChecks
        return candidate
    }
}
