import Foundation

@main
enum WidgetStoreChecks {
    static func main() {
        var bytes = try! Data(contentsOf: URL(fileURLWithPath: "Resources/WarshCues.tsv"))
        let cues = DailyCue.verified(bytes)
        bytes[0] ^= 1
        precondition(DailyCue.verified(bytes).isEmpty)
        precondition(cues.count == 480 && Set(cues.map(\.verse)).count == 480)
        precondition(DailyCue.parse("0\tx\tx\n9999\tz\tz").isEmpty)
        var civil = Calendar(identifier: .gregorian)
        civil.timeZone = TimeZone(identifier: "Africa/Casablanca")!
        let first = civil.date(from: DateComponents(year: 2025, month: 12, day: 1))!
        var seen = Set<Int>()
        for offset in 0..<480 {
            let date = civil.date(byAdding: .day, value: offset, to: first)!
            let index = DailyCue.index(on: date, calendar: civil)
            precondition(index == DailyCue.index(on: date.addingTimeInterval(43200), calendar: civil))
            precondition(cues.indices.contains(index) && seen.insert(index).inserted)
        }
        let catalog = GalleryItem.all
        precondition(Set(catalog.map(\.id)).count == 12)
        precondition(GalleryItem.Size.allCases.map { size in catalog.filter { $0.supports(size) }.count } == [5, 10, 1, 9, 3, 1])
        precondition(GalleryItem.review.matches("مُرَاجَعَة") && GalleryItem.review.matches("HIFZ"))
        precondition(GalleryItem.opening.matches("اكمل الاية") && GalleryItem.shortcuts.matches("bookmark"))
        precondition(GalleryItem.review.matches("المراجعة") && GalleryItem.minimal.matches("مواقيت الصلاة"))
        precondition(!GalleryItem.review.matches("prayer"))
        precondition(GalleryItem.design(.ringCountdown).matches("عد تنازلي"))
        let styles = LockScreenWidgetStyle.allCases
        precondition(styles.count == 8 && Set(styles.map(\.widgetKind)).count == 8)
        precondition(Set(styles.map(\.title)).count == 8)
        precondition(styles.filter { $0.naturalFamily == .circular }.count == 2)
        let suite = "Awdah.Test.\(UUID().uuidString)"
        let shared = UserDefaults(suiteName: suite)!
        defer { shared.removePersistentDomain(forName: suite) }
        let app = SharedStore(defaults: shared)
        let widget = SharedStore(defaults: shared)
        precondition(widget.coordinates == nil)
        var legacy = PrayerSettings()
        legacy.lockScreenStyle = .compactGrid
        app.settings = legacy
        var chosen = widget.designs
        precondition(chosen.chosen(lock: true, round: false) == .compactGrid)
        precondition(chosen.chosen(lock: true, round: true) == .ringCountdown)
        chosen.choose(.currentProgress, lock: true)
        chosen.choose(.ringCountdown, lock: false)
        chosen.choose(.prayerWave, lock: false)
        app.designs = chosen
        precondition(widget.designs.chosen(lock: false, round: true) == .ringCountdown)
        precondition(widget.designs.chosen(lock: false, round: false) == .prayerWave)
        precondition(widget.designs.chosen(lock: true, round: true) == .currentProgress)
        precondition(widget.designs.chosen(lock: true, round: false) == .compactGrid)
        chosen.resetHome(small: true)
        app.designs = chosen
        precondition(widget.designs.chosen(lock: false, round: true) == nil)
        precondition(widget.designs.chosen(lock: false, round: false) == .prayerWave)
        let now = Date()
        let card = ReviewCard(day: now, title: "Example", detail: "Hizb 1")
        precondition(widget.reviewCard(on: now) == nil)
        precondition(app.setReviewCard(card))
        precondition(!app.setReviewCard(card))
        precondition(widget.reviewCard(on: now) == card)
        precondition(widget.reviewCard(on: Calendar.current.date(byAdding: .day, value: 1, to: now)!) == nil)
        precondition(app.setReviewCard(nil))
        precondition(widget.reviewCard(on: now) == nil && !app.setReviewCard(nil))
        var settings = app.settings
        settings.lockScreenStyle = .compactGrid
        settings.notifyIsha = false
        app.settings = settings
        app.setCoordinates(latitude: 33.57, longitude: -7.59, name: "Casablanca")
        precondition(widget.coordinates?.latitude == 33.57 && widget.locationName == "Casablanca")
        app.setCoordinates(latitude: 0, longitude: 0, name: nil)
        precondition(widget.coordinates?.longitude == 0 && widget.locationName == "Current Location")
        app.clearLocation()
        precondition(widget.coordinates == nil && widget.locationName == "Current Location")
        precondition(widget.settings == settings)
        print("Passed widget location updates, stale label removal, revocation and preference retention.")
    }
}
