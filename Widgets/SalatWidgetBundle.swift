//
//  SalatWidgetBundle.swift
//  SalatWidget — Widget Extension
//
//  Widget extension entry point.
//

import WidgetKit
import SwiftUI

#if AWDAH_WIDGET
@main
struct SalatWidgetBundle: WidgetBundle {
    var body: some Widget {
        SalatWidget()
        ReviewWidget()
        OpeningWidget()
        QuranShortcuts()
        PrayerDesigns().body
    }
}

private struct PrayerDesigns: WidgetBundle {
    var body: some Widget {
        PrayerWaveWidget()
        CountdownCardWidget()
        CurrentAndNextWidget()
        AllPrayersListWidget()
        MorePrayerDesigns().body
    }
}

private struct MorePrayerDesigns: WidgetBundle {
    var body: some Widget {
        CompactGridWidget()
        NextPrayerDetailWidget()
        RingCountdownWidget()
        CurrentProgressWidget()
    }
}

private struct PrayerWaveWidget: PrayerStyleWidget { let style = LockScreenWidgetStyle.prayerWave }
private struct CountdownCardWidget: PrayerStyleWidget { let style = LockScreenWidgetStyle.countdownCard }
private struct CurrentAndNextWidget: PrayerStyleWidget { let style = LockScreenWidgetStyle.currentAndNext }
private struct AllPrayersListWidget: PrayerStyleWidget { let style = LockScreenWidgetStyle.allPrayersList }
private struct CompactGridWidget: PrayerStyleWidget { let style = LockScreenWidgetStyle.compactGrid }
private struct NextPrayerDetailWidget: PrayerStyleWidget { let style = LockScreenWidgetStyle.nextPrayerDetail }
private struct RingCountdownWidget: PrayerStyleWidget { let style = LockScreenWidgetStyle.ringCountdown }
private struct CurrentProgressWidget: PrayerStyleWidget { let style = LockScreenWidgetStyle.currentProgress }

private protocol PrayerStyleWidget: Widget {
    var style: LockScreenWidgetStyle { get }
}

private extension PrayerStyleWidget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: style.widgetKind, provider: SalatTimelineProvider()) { entry in
            FixedPrayerView(entry: entry, style: style)
                .widgetURL(URL(string: "salatwidget://prayers"))
        }
        .configurationDisplayName(Text(LocalizedStringKey(style.title)))
        .description("Prayer times for your saved location. This design stays fixed.")
        .supportedFamilies(style.naturalFamily == .circular
                           ? [.accessoryCircular, .systemSmall] : [.accessoryRectangular, .systemMedium])
    }
}

private struct FixedPrayerView: View {
    let entry: SalatEntry
    let style: LockScreenWidgetStyle
    @Environment(\.widgetFamily) private var family
    var body: some View {
        if family == .accessoryCircular || family == .accessoryRectangular {
            LockScreenRootView(entry: entry, style: style)
        } else {
            PrayerHomeCard(entry: entry, style: style)
        }
    }
}
#endif

private struct ReviewEntry: TimelineEntry {
    let date: Date
    let card: ReviewCard?
}

private struct ReviewProvider: TimelineProvider {
    func placeholder(in context: Context) -> ReviewEntry {
        ReviewEntry(date: Date(), card: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (ReviewEntry) -> Void) {
        let now = Date()
        completion(ReviewEntry(date: now, card: context.isPreview ? nil : SharedStore.shared.reviewCard(on: now)))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ReviewEntry>) -> Void) {
        let now = Date()
        let midnight = Calendar.current.dateInterval(of: .day, for: now)?.end ?? now.addingTimeInterval(86400)
        let current = ReviewEntry(date: now, card: SharedStore.shared.reviewCard(on: now))
        completion(Timeline(entries: [current, ReviewEntry(date: midnight, card: nil)], policy: .atEnd))
    }
}

private struct ReviewWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: ReviewCard.kind, provider: ReviewProvider()) { entry in
            ReviewWidgetView(card: entry.card)
                .widgetURL(URL(string: "awdah://today"))
        }
        .configurationDisplayName("Awdah · Daily review")
        .description("Open Today. Show your passage only if you choose to in Awdah.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
    }
}

struct ReviewWidgetView: View {
    let card: ReviewCard?
    @Environment(\.widgetFamily) private var systemFamily
    var previewFamily: WidgetFamily? = nil
    private var family: WidgetFamily { previewFamily ?? systemFamily }
    private var background: some View {
        LinearGradient(colors: [Color(red: 0.07, green: 0.28, blue: 0.25),
                                Color(red: 0.03, green: 0.13, blue: 0.16)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    var body: some View {
        if family == .accessoryRectangular {
            Label("Daily review", systemImage: "book").font(.headline)
            .lockScreenContainer(background: false)
        } else if previewFamily != nil {
            content.padding(14).background(background)
        } else if #available(iOS 17, *) {
            content.containerBackground(for: .widget) { background }
        } else {
            content.padding(14).background(background)
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Image(systemName: "book")
                Text(verbatim: "Awdah").font(.caption.bold())
                Spacer()
                Text("عودة").font(.headline)
            }.foregroundStyle(Color.mint)
            Spacer(minLength: 2)
            Text(LocalizedStringKey(card?.title ?? "Daily review"))
                .font(family == .systemSmall ? .headline : .title2.bold())
                .lineLimit(2).minimumScaleFactor(0.75)
            Text(LocalizedStringKey(card?.detail ?? "Open Today"))
                .font(.caption).lineLimit(2).minimumScaleFactor(0.8)
            if family == .systemMedium, let h = card?.hizb, let count = card?.firmInHizb {
                Link(destination: URL(string: "awdah://map")!) {
                    HStack {
                        Text("Hizb \(h)").font(.caption.bold())
                        ForEach(0..<8, id: \.self) { i in
                            Capsule().fill(i < count ? Color.mint : Color.white.opacity(0.24))
                                .frame(height: 6)
                        }
                        Text("\(count)/8").font(.caption.monospacedDigit())
                    }
                }.accessibilityLabel("Hizb \(h), \(count) of 8 firm. Open My Quran")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .foregroundStyle(.white)
        .privacySensitive(card != nil)
    }
}

private struct OpeningEntry: TimelineEntry {
    let date: Date
    let cue: DailyCue?
}

private struct OpeningProvider: TimelineProvider {
    private static let cues = DailyCue.bundled

    private func entry(_ date: Date) -> OpeningEntry {
        let cue = Self.cues.count == 480 ? Self.cues[DailyCue.index(on: date)] : nil
        return OpeningEntry(date: date, cue: cue)
    }

    func placeholder(in context: Context) -> OpeningEntry { entry(Date()) }
    func getSnapshot(in context: Context, completion: @escaping (OpeningEntry) -> Void) {
        completion(entry(Date()))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<OpeningEntry>) -> Void) {
        let now = Date()
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        var entries = [entry(now)]
        for day in 1...7 {
            if let date = calendar.date(byAdding: .day, value: day, to: today) {
                entries.append(entry(date))
            }
        }
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

private struct OpeningWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "AwdahOpening", provider: OpeningProvider()) { entry in
            OpeningView(cue: entry.cue)
                .widgetURL(URL(string: entry.cue.map { "awdah://cue/\($0.verse)" } ?? "awdah://read"))
        }
        .configurationDisplayName("Awdah · Finish the ayah")
        .description("Recite from two opening words. Tap to check the ayah in Moroccan Warsh.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
    }
}

struct OpeningView: View {
    let cue: DailyCue?
    @Environment(\.widgetFamily) private var systemFamily
    var previewFamily: WidgetFamily? = nil
    private var family: WidgetFamily { previewFamily ?? systemFamily }
    @ViewBuilder var body: some View {
        if family == .accessoryRectangular {
            VStack(alignment: .leading, spacing: 1) {
                if let cue {
                    opening(cue, size: 22)
                    Text(cue.reference).font(.caption2).lineLimit(1).minimumScaleFactor(0.7)
                } else { Text("Open Quran") }
            }
            .lockScreenContainer(background: false)
        } else if previewFamily != nil {
            content.padding(14).background(background)
        } else if #available(iOS 17, *) {
            content.containerBackground(for: .widget) { background }
        } else {
            content.padding(14).background(background)
        }
    }
    // Fit the complete, unmodified excerpt or show a prompt. Never truncate a word.
    private func opening(_ cue: DailyCue, size: CGFloat) -> some View {
        ViewThatFits {
            Text(verbatim: cue.opening)
                .font(.custom("ScheherazadeNew-Regular", fixedSize: size)).fixedSize()
            Text(verbatim: cue.opening)
                .font(.custom("ScheherazadeNew-Regular", fixedSize: 18)).fixedSize()
            Text("Open Quran").font(.caption)
        }
    }

    private var background: some View {
        LinearGradient(colors: [Color(red: 0.14, green: 0.16, blue: 0.30),
                                Color(red: 0.05, green: 0.08, blue: 0.17)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }
    private var content: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Finish the ayah").font(.caption.bold()).foregroundStyle(.yellow)
            Spacer(minLength: 2)
            if let cue {
                opening(cue, size: 27)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            Spacer(minLength: 2)
            Text(cue?.reference ?? "Open Quran").font(.caption).lineLimit(1).minimumScaleFactor(0.75)
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .foregroundStyle(.white)
    }
}

private struct ShortcutEntry: TimelineEntry { let date: Date }
private struct ShortcutProvider: TimelineProvider {
    func placeholder(in context: Context) -> ShortcutEntry { ShortcutEntry(date: Date()) }
    func getSnapshot(in context: Context, completion: @escaping (ShortcutEntry) -> Void) {
        completion(placeholder(in: context))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<ShortcutEntry>) -> Void) {
        completion(Timeline(entries: [placeholder(in: context)], policy: .never))
    }
}

private struct QuranShortcuts: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "AwdahShortcuts", provider: ShortcutProvider()) { _ in
            ShortcutView().widgetURL(URL(string: "awdah://bookmark"))
        }
        .configurationDisplayName("Awdah · Quran shortcuts")
        .description("Resume reading from your bookmark. The Home Screen version also opens Today and My Quran.")
        .supportedFamilies([.systemMedium, .accessoryCircular, .accessoryInline, .accessoryRectangular])
    }
}

struct ShortcutView: View {
    var previewFamily: WidgetFamily? = nil
    @Environment(\.widgetFamily) private var systemFamily
    private var family: WidgetFamily { previewFamily ?? systemFamily }
    @ViewBuilder var body: some View {
        switch family {
        case .accessoryCircular:
            Image(systemName: "bookmark.fill").font(.title2).accessibilityLabel("Resume reading")
                .lockScreenContainer(background: true)
        case .accessoryInline:
            Label("Resume Quran", systemImage: "bookmark").lockScreenContainer(background: false)
        case .accessoryRectangular:
            Label("Resume reading", systemImage: "book.closed").lockScreenContainer(background: false)
        default:
            if previewFamily != nil {
                links.padding().frame(maxWidth: .infinity, maxHeight: .infinity).background(.background)
            } else if #available(iOS 17, *) {
                links.containerBackground(.background, for: .widget)
            } else {
                links.padding().background(.background)
            }
        }
    }

    private var links: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Awdah · عودة").font(.headline)
            HStack {
                shortcut("Bookmark", "bookmark", "bookmark.fill")
                shortcut("Today", "today", "book")
                shortcut("My Quran", "map", "square.grid.3x3")
            }
        }
    }

    private func shortcut(_ label: String, _ host: String, _ icon: String) -> some View {
        Link(destination: URL(string: "awdah://" + host)!) {
            VStack(spacing: 8) {
                Image(systemName: icon).font(.title2).foregroundStyle(.teal).widgetAccentable()
                Text(LocalizedStringKey(label)).font(.caption.weight(.medium)).lineLimit(1).minimumScaleFactor(0.75)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.teal.opacity(0.09), in: RoundedRectangle(cornerRadius: 15))
        }
    }
}
