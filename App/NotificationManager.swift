//
//  NotificationManager.swift
//  SalatWidget — App
//
//  Schedules local notifications for each prayer using UNUserNotificationCenter.
//  Reminders use the system sound and are scheduled entirely on device.
//

import SwiftUI
import UserNotifications

struct NotificationManager {

    static let shared = NotificationManager()

    /// How many days ahead to pre-schedule (iOS caps pending requests at 64).
    private let daysAhead = 5

    /// Ask for alert + sound permission. Returns whether it was granted.
    @discardableResult
    func requestAuthorization() async -> Bool {
        let center = UNUserNotificationCenter.current()
        return (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
    }

    func clearPrayers() async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests()
        guard !Task.isCancelled else { return }
        let ids = pending.map(\.identifier).filter { id in
            PrayerName.obligatory.contains { id.hasPrefix($0.rawValue + "-") }
        }
        center.removePendingNotificationRequests(withIdentifiers: ids)
    }

    /// Clear and rebuild the pending notifications from current settings.
    func reschedule(using settings: PrayerSettings, latitude: Double, longitude: Double) async {
        let center = UNUserNotificationCenter.current()
        await clearPrayers()

        guard !Task.isCancelled, settings.notificationsEnabled else { return }

        let calendar = Calendar.current
        let now = Date()

        for dayOffset in 0..<daysAhead {
            guard
                let day = calendar.date(byAdding: .day, value: dayOffset, to: now),
                let daily = PrayerTimeService.dailyTimes(for: day,
                                                         latitude: latitude,
                                                         longitude: longitude,
                                                         settings: settings)
            else { continue }

            for prayerTime in daily.times where PrayerName.obligatory.contains(prayerTime.prayer) {
                guard settings.notify(for: prayerTime.prayer), prayerTime.date > now else { continue }
                schedule(prayerTime, calendar: calendar, center: center)
            }
        }
    }

    private func schedule(_ prayerTime: PrayerTime,
                          calendar: Calendar,
                          center: UNUserNotificationCenter) {
        let content = UNMutableNotificationContent()
        content.title = prayerTime.prayer.displayName
        content.body = "It's time for \(prayerTime.prayer.displayName) prayer."
        content.sound = .default

        let comps = calendar.dateComponents([.year, .month, .day, .hour, .minute],
                                            from: prayerTime.date)
        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
        let id = "\(prayerTime.prayer.rawValue)-\(Int(prayerTime.date.timeIntervalSince1970))"

        center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }
}

private struct ReviewReminder: Codable, Identifiable, Equatable {
    let id: String
    let title: String
    let suggestion: String
    var minutes: Int
    var days = Set(1...7)
    var enabled = false
    var audible = true
    var message = ""

    static let defaults = [
        ReviewReminder(id: "review", title: "Quran review", suggestion: "Take a few minutes to revisit a familiar passage.", minutes: 480),
        ReviewReminder(id: "evening", title: "Evening recall", suggestion: "Try reciting today’s passage from memory.", minutes: 1200),
        ReviewReminder(id: "listener", title: "Weekly listener", suggestion: "Choose a passage to recite to your listener.", minutes: 1080, days: [6])
    ]

    var bodyText: String {
        let value = message.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? NSLocalizedString(suggestion, comment: "") : value
    }

    func adaptiveRequests(plan: MurajaaPlan, discreet: Bool) -> [UNNotificationRequest] {
        plan.reminderDates(now: Date(), days: days, minutes: minutes).enumerated().map { i, date in
            let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
            return UNNotificationRequest(identifier: "review.adaptive.\(i)",
                content: request(day: nil, discreet: discreet).content,
                trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false))
        }
    }

    func request(day: Int?, discreet: Bool, preview: Bool = false) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        if !preview { content.categoryIdentifier = "awdah." + id }
        content.title = discreet ? "Awdah" : NSLocalizedString(title, comment: "")
        content.body = discreet ? String(localized: "Your reminder is ready.") : bodyText
        if audible { content.sound = .default }
        if let day {
            var parts = DateComponents()
            parts.weekday = day
            parts.hour = minutes / 60
            parts.minute = minutes % 60
            return UNNotificationRequest(identifier: "review.\(id).\(day)", content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: true))
        }
        return UNNotificationRequest(identifier: "review.preview", content: content,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: 10, repeats: false))
    }
}

@MainActor
enum AdaptiveReminders {
    static var refresh: Task<Void, Never>?
    static func update(_ plan: MurajaaPlan) {
        let defaults = UserDefaults.standard
        guard defaults.bool(forKey: "review.reminders.adaptive"),
              let data = defaults.data(forKey: "review.reminders.v1"),
              let items = try? JSONDecoder().decode([ReviewReminder].self, from: data),
              let review = items.first(where: { $0.id == "review" && $0.enabled }) else { return }
        if plan.completed(on: Date()) {
            UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["review.snooze.review"])
        }
        refresh?.cancel()
        refresh = Task {
            do {
                try await Task.sleep(nanoseconds: 300_000_000)
                let center = UNUserNotificationCenter.current()
                let existing = await center.pendingNotificationRequests().filter { $0.identifier.hasPrefix("review.adaptive.") }
                let wanted = review.adaptiveRequests(plan: plan, discreet: defaults.bool(forKey: "review.reminders.private"))
                let ids = Set(wanted.map(\.identifier))
                try Task.checkCancellation()
                center.removePendingNotificationRequests(withIdentifiers: existing.map(\.identifier).filter { !ids.contains($0) })
                for request in wanted {
                    try Task.checkCancellation()
                    if let old = existing.first(where: { $0.identifier == request.identifier }),
                       old.trigger?.isEqual(request.trigger) == true && old.content.isEqual(request.content) { continue }
                    try await center.add(request)
                }
            } catch is CancellationError { return }
            catch { defaults.set(true, forKey: "review.reminders.failed") }
        }
    }
}

struct ReviewReminders: View {
    @EnvironmentObject private var store: ReviewStore
    @AppStorage("review.reminders.adaptive") private var adaptive = false
    @AppStorage("review.reminders.failed") private var failed = false
    @State private var skipDraft = false
    @AppStorage("review.reminders.v1") private var saved = Data()
    @AppStorage("review.reminders.private") private var discreet = false
    @State private var items = ReviewReminder.defaults
    @State private var busy = false
    @State private var blocked = false
    @State private var status = ""
    @State private var privateDraft = false
    @Environment(\.scenePhase) private var phase
    @Environment(\.openURL) private var openURL
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Form {
            if blocked {
                Section {
                    Button("Open notification settings") {
                        if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                    }
                } footer: { Text("Allow notifications in Settings, then save again.") }
            }
            Section {
                Toggle("Hide reminder details", isOn: $privateDraft)
                Toggle("Skip completed reviews", isOn: $skipDraft)
                if skipDraft {
                    Text("Quran review alerts skip days you’ve already graded. Open Awdah every three weeks to renew them. Evening and listener reminders keep repeating.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                if failed { Text("Couldn’t refresh reminders. Save again to retry.") }
            } footer: {
                Text("These reminders work offline without location. Hidden reminders say “Your reminder is ready.” Prayer alerts are separate in Salat settings.")
            }
            Section {
                Text("Press and hold a saved reminder to open Awdah or get another alert in 15 minutes. Saving a new schedule clears postponed alerts.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            ForEach($items) { $item in
                ReminderEditor(item: $item, discreet: privateDraft) {
                    Task { await apply(preview: item) }
                }
            }
        }
        .navigationTitle("My reminders")
        .disabled(busy)
        .interactiveDismissDisabled(busy)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") { Task { await apply(preview: nil) } }.disabled(busy)
            }
        }
        .onAppear {
            items = (try? JSONDecoder().decode([ReviewReminder].self, from: saved)) ?? ReviewReminder.defaults
            privateDraft = discreet
            skipDraft = adaptive
        }
        .task(id: phase) {
            blocked = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .denied
        }
        .alert("Reminders", isPresented: Binding(get: { !status.isEmpty }, set: { if !$0 { status = "" } })) {
            Button("OK") { status = "" }
        } message: { Text(LocalizedStringKey(status)) }
    }

    @MainActor private func apply(preview: ReviewReminder?) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        let center = UNUserNotificationCenter.current()
        let active = items.filter(\.enabled)
        if preview != nil || !active.isEmpty {
            guard await NotificationManager.shared.requestAuthorization() else {
                blocked = true
                status = "Notification access is off. Your saved schedule hasn’t changed."
                return
            }
        }
        do {
            if let preview {
                try await center.add(preview.request(day: nil, discreet: privateDraft, preview: true))
                status = "Lock your phone now to see a test in 10 seconds. Your schedule hasn’t changed."
                return
            }
            let data = try JSONEncoder().encode(items)
            AdaptiveReminders.refresh?.cancel()
            let requests = active.flatMap { item -> [UNNotificationRequest] in
                if skipDraft && item.id == "review" {
                    return item.adaptiveRequests(plan: store.plan, discreet: privateDraft)
                }
                return item.days.map { item.request(day: $0, discreet: privateDraft) }
            }
            let previous = await center.pendingNotificationRequests().filter { $0.identifier.hasPrefix("review.") }
            let keep = Set(requests.map(\.identifier))
            center.removePendingNotificationRequests(withIdentifiers: previous.map(\.identifier).filter { !keep.contains($0) })
            do {
                for request in requests { try await center.add(request) }
            } catch {
                center.removePendingNotificationRequests(withIdentifiers: requests.map(\.identifier))
                for old in previous where old.identifier != "review.preview" { try? await center.add(old) }
                throw error
            }
            let delivered = await center.deliveredNotifications()
            center.removeDeliveredNotifications(withIdentifiers: delivered.map { $0.request.identifier }.filter { $0.hasPrefix("review.") })
            adaptive = skipDraft
            failed = false
            saved = data
            discreet = privateDraft
            dismiss()
        } catch {
            status = "Couldn’t schedule reminders. Check notification access and save again."
        }
    }
}

private struct ReminderEditor: View {
    @Binding var item: ReviewReminder
    let discreet: Bool
    let test: () -> Void

    private var time: Binding<Date> {
        Binding(get: {
            Calendar.current.date(from: DateComponents(year: 2024, month: 1, day: 15,
                hour: item.minutes / 60, minute: item.minutes % 60)) ?? Date()
        }, set: { date in
            let calendar = Calendar.current
            item.minutes = calendar.component(.hour, from: date) * 60 + calendar.component(.minute, from: date)
        })
    }

    var body: some View {
        Section {
            Toggle(LocalizedStringKey(item.title), isOn: $item.enabled)
            if item.enabled {
                DatePicker("Time", selection: time, displayedComponents: .hourAndMinute)
                DisclosureGroup(item.days.count == 7 ? LocalizedStringKey("Every day") : LocalizedStringKey("Repeat · \(item.days.count) of 7 days")) {
                    ForEach(0..<7, id: \.self) { index in
                        let day = (Calendar.current.firstWeekday + index - 1) % 7 + 1
                        Toggle(Calendar.current.weekdaySymbols[day - 1], isOn: Binding(
                            get: { item.days.contains(day) },
                            set: { selected in
                                if selected { item.days.insert(day) }
                                else if item.days.count > 1 { item.days.remove(day) }
                            }))
                            .disabled(item.days == [day])
                    }
                }
                Toggle("Sound", isOn: $item.audible)
                if !discreet {
                    TextField("Custom message", text: $item.message, axis: .vertical)
                        .lineLimit(1...3)
                        .onChange(of: item.message) { value in
                            if value.count > 160 { item.message = String(value.prefix(160)) }
                        }
                }
                VStack(alignment: .leading, spacing: 5) {
                    Label(LocalizedStringKey(discreet ? "Awdah" : item.title), systemImage: "bell.fill").font(.headline)
                    Text(discreet ? String(localized: "Your reminder is ready.") : item.bodyText).foregroundStyle(.secondary)
                }.padding(.vertical, 6)
                Button("Send a test in 10 seconds", action: test)
            }
        }
    }
}


enum ReminderRoute: Hashable {
    case practice(Passage)
    case listener
}

@MainActor
final class ReminderInbox: ObservableObject {
    static let shared = ReminderInbox()
    @Published var pending: String?
}

final class ReminderDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        let open = UNNotificationAction(identifier: "open", title: String(localized: "Open Awdah"), options: .foreground)
        let later = UNNotificationAction(identifier: "later", title: String(localized: "Remind me in 15 minutes"), options: [])
        center.setNotificationCategories(Set(ReviewReminder.defaults.map {
            UNNotificationCategory(identifier: "awdah." + $0.id, actions: [open, later],
                                   intentIdentifiers: [], options: [])
        }))
        return true
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse) async {
        let request = response.notification.request
        guard let kind = ReviewReminder.defaults.first(where: {
            request.content.categoryIdentifier == "awdah." + $0.id
        })?.id else { return }
        switch response.actionIdentifier {
        case "open", UNNotificationDefaultActionIdentifier:
            await MainActor.run { ReminderInbox.shared.pending = kind }
        case "later":
            let defaults = UserDefaults.standard
            // Resolve current preferences so an old alert cannot restore a private message.
            guard let data = defaults.data(forKey: "review.reminders.v1"),
                  let items = try? JSONDecoder().decode([ReviewReminder].self, from: data),
                  let item = items.first(where: { $0.id == kind && $0.enabled }) else { return }
            let discreet = defaults.bool(forKey: "review.reminders.private")
            let snooze = UNNotificationRequest(identifier: "review.snooze." + kind,
                content: item.request(day: nil, discreet: discreet).content,
                trigger: UNTimeIntervalNotificationTrigger(timeInterval: 900, repeats: false))
            do { try await center.add(snooze) }
            catch { defaults.set(true, forKey: "review.reminders.failed") }
        default: break
        }
    }
}
