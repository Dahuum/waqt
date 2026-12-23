//
//  SalatWidgetBundle.swift
//  SalatWidget — Widget Extension
//
//  Widget extension entry point.
//

import WidgetKit
import SwiftUI

@main
struct SalatWidgetBundle: WidgetBundle {
    var body: some Widget {
        SalatWidget()
        ReviewWidget()
    }
}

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
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

private struct ReviewWidgetView: View {
    let card: ReviewCard?
    @Environment(\.widgetFamily) private var family
    private var background: some View {
        LinearGradient(colors: [Color(red: 0.07, green: 0.28, blue: 0.25),
                                Color(red: 0.03, green: 0.13, blue: 0.16)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    var body: some View {
        if #available(iOS 17, *) {
            content.containerBackground(for: .widget) { background }
        } else {
            content.padding(14).background(background)
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Image(systemName: "book")
                Text("Awdah").font(.caption.bold())
                Spacer()
                Text("عودة").font(.headline)
            }.foregroundStyle(Color.mint)
            Spacer(minLength: 2)
            Text(card?.title ?? "Daily review")
                .font(family == .systemSmall ? .headline : .title2.bold())
                .lineLimit(2).minimumScaleFactor(0.75)
            Text(card?.detail ?? "Open Today")
                .font(.caption).lineLimit(2).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .foregroundStyle(.white)
        .privacySensitive(card != nil)
    }
}
