import Foundation

@main
enum MurajaaChecks {
    static func main() throws {
        let all = Passage.all
        precondition(all.count == 480)
        precondition(MushafIndex.names.count == 114 && MushafIndex.arabic.count == 114)
        precondition(MushafIndex.surahs.count == 114)
        precondition(all.first!.first == 1 && all.last!.last == 6214)
        precondition(all.filter(\.startsMidAyah).count == 12)
        precondition(Passage.reference(6214) == "An-Nas 6")
        for p in all {
            precondition(p.first <= p.last && !p.range.isEmpty)
            if p.id > 1 {
                precondition(p.first == all[p.id - 2].last + (p.startsMidAyah ? 0 : 1))
            }
        }
        for juz in 1...30 {
            let parts = all.filter { $0.juz == juz }
            precondition(parts.count == 16)
            precondition(Set(parts.map(\.hizb)) == [2 * juz - 1, 2 * juz])
        }

        let today = Date(timeIntervalSince1970: 1_800_000_000)
        let tomorrow = today.addingTimeInterval(86_400)
        let later = today.addingTimeInterval(40 * 86_400)
        var reminders = MurajaaPlan()
        let midnight = Calendar.current.startOfDay(for: today)
        let weekdays = Set(1...7)
        precondition(reminders.reminderDates(now: midnight, days: weekdays, minutes: 600).count == 21)
        reminders.grade(all[0], .firm, at: midnight)
        precondition(reminders.reminderDates(now: midnight, days: weekdays, minutes: 600).count == 20)
        let weekday = Calendar.current.component(.weekday, from: midnight)
        precondition(reminders.reminderDates(now: midnight, days: [weekday], minutes: 600).count == 2)
        precondition(reminders.reminderDates(now: midnight, days: [], minutes: 600).isEmpty)
        var recap = MurajaaPlan()
        let date = midnight.addingTimeInterval(3600)
        recap.grade(all[0], .rusty, at: midnight)
        recap.grade(all[1], .firm, at: date)
        recap.grade(all[2], .firm, at: tomorrow)
        recap.resume(all[3], at: all[3].last)
        precondition(recap.reminderPassage(evening: false, now: date) == all[3])
        precondition(recap.reminderPassage(evening: true, now: date) == all[1])
        precondition(recap.reminderPassage(evening: true, now: date, focus: 2).juz == 2)
        precondition(recap.weekSnapshot(at: date).passages == 2)
        precondition(recap.weekSnapshot(at: date).firm == 1)
        precondition(recap.weekSnapshot(at: later).passages == 0)
        precondition(recap.reminderPassage(evening: true, now: later) == all[3])
        var upkeep = MurajaaPlan()
        for p in all { upkeep.grade(p, .firm, at: today) }
        for h in 1...60 { precondition(upkeep.firmInHizb(h) == 8) }
        upkeep.confirmListener(juz: 1, at: today)
        let week = Calendar.current.date(byAdding: .day, value: 7, to: today)!
        precondition(upkeep.maintenance(at: tomorrow).isEmpty)
        precondition(upkeep.maintenance(at: week).count == 464)
        precondition(upkeep.maintenance(at: week, focus: 1).isEmpty)
        precondition(upkeep.maintenance(at: later, focus: 1).count == 16)
        upkeep.resume(all[0], at: all[0].first)
        upkeep.grade(all[1], .rusty, at: today)
        precondition(upkeep.maintenance(at: later).first == all[2])
        precondition(upkeep.firmInHizb(1) == 7)
        var focusPlan = MurajaaPlan()
        focusPlan.resume(all[4], at: all[4].last)
        for juz in 1...30 {
            precondition(focusPlan.next(at: today, focus: juz).juz == juz)
        }
        precondition(focusPlan.next(at: today, focus: 31) == all[4])
        precondition(focusPlan.next(at: today) == all[4])

        var retry = MurajaaPlan()
        let hard = all[37]
        retry.sample(hard, grade: .notYet)
        precondition(retry.next(at: later) != hard)
        retry.grade(hard, .firm, at: today)
        retry.grade(hard, .notYet, at: today, difficulty: hard.last, prayer: "Sunnah")
        precondition(retry.next(at: today) != hard)
        precondition(retry.next(at: tomorrow) == hard)
        retry.grade(hard, .notYet, at: tomorrow, difficulty: hard.last)
        precondition(retry.next(at: tomorrow.addingTimeInterval(2 * 86400)) != hard)
        precondition(retry.next(at: tomorrow.addingTimeInterval(3 * 86400)) == hard)
        retry.grade(hard, .firm, at: later)
        precondition(retry.next(at: later.addingTimeInterval(86400)) != hard)

        var plan = MurajaaPlan()
        precondition(plan.next(at: today).id == 1)
        for hizb in 1...60 {
            let spot = plan.nextSpot!
            precondition(spot.hizb == hizb)
            plan.sample(spot, grade: hizb == 60 ? .rusty : .firm)
        }
        precondition(plan.nextSpot == nil && plan.spotsDone == 60)
        precondition(plan.firmCount(in: 1) == 0)
        let rusty = plan.next(at: today)
        precondition(rusty.hizb == 60)
        plan.grade(rusty, .firm, at: today)
        precondition(plan.completed(on: today) && !plan.completed(on: later))
        precondition(plan.next(at: tomorrow) == plan.next(at: later))
        plan.grade(rusty, .rusty, at: today, difficulty: rusty.last, prayer: "Sunnah")
        precondition(plan.next(at: today) != rusty && plan.next(at: tomorrow) == rusty)
        plan.grade(rusty, .firm, at: today, prayer: "Night prayer")
        precondition(plan.prayers.count == 1 && plan.reviews[rusty.id]?.difficulty == rusty.last)
        for p in all.prefix(15) { plan.grade(p, .firm, at: today) }
        plan.confirmListener(juz: 1, at: today)
        precondition(plan.heard.isEmpty)
        plan.grade(all[15], .firm, at: today)
        precondition(plan.heard.isEmpty)
        plan.confirmListener(juz: 1, at: tomorrow)
        precondition(plan.heard[1] == tomorrow)
        let paused = all[51]
        plan.resume(paused, at: paused.last)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let storage = PlanFile(folder: folder)
        try storage.save(plan)
        var saved = try storage.load()
        precondition(saved.next(at: later) == paused && saved.bookmarks[paused.id] == paused.last)
        precondition(saved.heard[1] == tomorrow && saved.spots == plan.spots && saved.prayers.count == 1)
        saved.grade(paused, .firm, at: later)
        precondition(saved.bookmarks.isEmpty && saved.next(at: later) == rusty)

        // Even a long run of difficult sessions must explore the entire Quran.
        var rotation = MurajaaPlan()
        let legacy = try JSONEncoder().encode(rotation)
        precondition(!String(decoding: legacy, as: UTF8.self).contains("repeatSessions"))
        rotation = try JSONDecoder().decode(MurajaaPlan.self, from: legacy)
        for day in 0..<(480 * 3) {
            let date = today.addingTimeInterval(Double(day) * 86400)
            let p = rotation.next(at: date)
            rotation.grade(p, day % 2 == 0 ? .rusty : .notYet, at: date)
            if rotation.reviews.count == 480 { break }
        }
        precondition(rotation.reviews.count == 480 && rotation.heard.isEmpty)
        precondition(rotation.reviews.values.allSatisfy { $0.grade != .firm })

        var full = MurajaaPlan()
        for p in all {
            full.grade(p, .firm, at: p.id == 23 ? today : tomorrow)
        }
        precondition(full.next(at: later).id == 23)
        print("Passed Warsh coverage, checks, daily scheduling, prayer feedback, listener gating, resume, storage and rotation.")
    }
}
