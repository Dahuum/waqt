//
//  LockScreenSupport.swift
//  SalatWidget — Widget Extension (Lock Screen)
//
//  Shared plumbing for the Lock Screen accessory styles: the family/style
//  router, the no-location placeholder, a container-background helper that works
//  on both iOS 16 and 17, and small computed values derived from a SalatEntry.
//
//  Lock Screen widgets are rendered by the system in a single desaturated tint,
//  so every style below is designed in monochrome/linework and uses
//  `.widgetAccentable()` to lift key elements into the accent group.
//

import WidgetKit
import SwiftUI

// MARK: - Derived values

extension SalatEntry {
    /// Elapsed fraction (0...1) of the current obligatory-prayer window.
    /// 0 = the last prayer just began, 1 = the next prayer is imminent.
    var windowProgress: Double {
        guard let start = currentPrayer?.date,
              let end = nextObligatory?.date,
              end > start else { return 0 }
        let fraction = date.timeIntervalSince(start) / end.timeIntervalSince(start)
        return min(max(fraction, 0), 1)
    }
}

// MARK: - Router

/// Picks the concrete Lock Screen view based on the widget family and the user's
/// selected `LockScreenWidgetStyle`. If a style is placed in the other family's
/// slot, it falls back to a sensible default for that family so it never renders
/// blank.
struct LockScreenRootView: View {
    var entry: SalatEntry
    @Environment(\.widgetFamily) private var family

    var style: LockScreenWidgetStyle? = nil

    @ViewBuilder var body: some View {
        if entry.hasLocation {
            let selected = style ?? entry.lockScreenStyle
            let fallback: LockScreenWidgetStyle = family == .accessoryCircular ? .ringCountdown : .countdownCard
            let actual = (selected.naturalFamily == .circular) == (family == .accessoryCircular) ? selected : fallback
            PrayerDesign(entry: entry, style: actual)
                .lockScreenContainer(background: actual.naturalFamily == .rectangular && actual != .prayerWave)
        } else {
            LockScreenPlaceholderView()
        }
    }
}

struct PrayerDesign: View {
    let entry: SalatEntry
    let style: LockScreenWidgetStyle

    @ViewBuilder var body: some View {
        switch style {
        case .ringCountdown: RingCountdownWidgetView(entry: entry)
        case .currentProgress: CurrentProgressWidgetView(entry: entry)
        case .prayerWave: PrayerWaveWidgetView(entry: entry)
        case .countdownCard: CountdownCardWidgetView(entry: entry)
        case .currentAndNext: CurrentAndNextWidgetView(entry: entry)
        case .allPrayersList: AllPrayersListWidgetView(entry: entry)
        case .compactGrid: CompactGridWidgetView(entry: entry)
        case .nextPrayerDetail: NextPrayerDetailWidgetView(entry: entry)
        }
    }
}

struct PrayerHomeCard: View {
    let entry: SalatEntry
    let style: LockScreenWidgetStyle

    var body: some View {
        VStack(spacing: 6) {
            if entry.hasLocation {
                HStack {
                    Image(systemName: "moon.stars.fill").foregroundStyle(.mint)
                    Text(entry.locationName).lineLimit(1).minimumScaleFactor(0.7)
                }.font(.caption.bold())
                Spacer(minLength: 0)
                PrayerDesign(entry: entry, style: style)
                    .frame(maxWidth: 245, maxHeight: 76)
                    .environment(\.colorScheme, .dark)
                    .tint(.mint)
                Spacer(minLength: 0)
                if let next = entry.nextObligatory {
                    HStack(spacing: 4) {
                        Text(LocalizedStringKey(next.prayer.displayName))
                        Text(next.date, style: .time)
                    }.font(.caption.bold()).lineLimit(1).minimumScaleFactor(0.75)
                }
            } else {
                Image(systemName: "location.slash")
                Text("Open Awdah to set location").font(.caption)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        #if !AWDAH_WIDGET
        .padding(15)
        #endif
        .foregroundStyle(.white)
        .widgetBackground(Color(red: 0.04, green: 0.19, blue: 0.21))
    }
}

// MARK: - Placeholder

/// Shown when the app hasn't cached a location yet.
struct LockScreenPlaceholderView: View {
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            if family == .accessoryCircular {
                Image(systemName: "location.slash")
                    .font(.headline)
            } else {
                HStack(spacing: 6) {
                    Image(systemName: "location.slash")
                    Text("Open Awdah to set location")
                        .font(.caption2)
                        .minimumScaleFactor(0.7)
                }
            }
        }
        .lockScreenContainer(background: family != .accessoryCircular)
    }
}

// MARK: - Container background (iOS 16 & 17 compatible)

extension View {
    /// Applies the widget container background required on iOS 17 while remaining
    /// valid on iOS 16. Pass `background: true` to show the subtle
    /// `AccessoryWidgetBackground()` behind rectangular "card" styles.
    @ViewBuilder
    func lockScreenContainer(background: Bool) -> some View {
        #if AWDAH_WIDGET
        if #available(iOS 17.0, *) {
            self.containerBackground(for: .widget) {
                if background { AccessoryWidgetBackground() }
            }
        } else if background {
            self.background(AccessoryWidgetBackground())
        } else {
            self
        }
        #else
        self
        #endif
    }
}
