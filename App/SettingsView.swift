//
//  SettingsView.swift
//  SalatWidget — App
//
//  Calculation method, manual angle/offset tuning, widget theme, and per-prayer
//  notification toggles. Writes straight into the bound `PrayerSettings`, which
//  ContentView persists to the shared store and mirrors to the widget.
//

import SwiftUI
import WidgetKit

struct SettingsView: View {

    @Binding var settings: PrayerSettings
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                calculationSection
                if settings.method.usesCustomAngles {
                    anglesSection
                }
                offsetsSection
                appearanceSection
                notificationsSection
                AwdahSupport()
            }
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    // MARK: Sections

    private var calculationSection: some View {
        Section("Calculation Method") {
            Picker("Method", selection: $settings.method) {
                ForEach(CalculationMethodOption.allCases) { method in
                    Text(method.displayName).tag(method)
                }
            }
            Toggle("Hanafi Asr", isOn: $settings.useHanafiAsr)
        }
    }

    private var anglesSection: some View {
        Section {
            angleField("Fajr angle", value: $settings.customFajrAngle)
            angleField("Isha angle", value: $settings.customIshaAngle)
        } header: {
            Text("Custom Angles")
        } footer: {
            Text("Twilight angles in degrees below the horizon. Morocco (Habous) uses fixed angles of 19° and 17°.")
        }
    }

    private var offsetsSection: some View {
        Section {
            offsetStepper("Fajr", value: $settings.offsetFajr)
            offsetStepper("Sunrise", value: $settings.offsetSunrise)
            offsetStepper("Dhuhr", value: $settings.offsetDhuhr)
            offsetStepper("Asr", value: $settings.offsetAsr)
            offsetStepper("Maghrib", value: $settings.offsetMaghrib)
            offsetStepper("Isha", value: $settings.offsetIsha)
        } header: {
            Text("Manual Offsets")
        } footer: {
            Text("Minutes added to (or subtracted from) each computed time.")
        }
    }

    private var appearanceSection: some View {
        Section {
            NavigationLink { WidgetGallery() } label: {
                Label("Browse widgets", systemImage: "square.grid.2x2")
            }
            NavigationLink { WidgetGallery(lock: true) } label: {
                Label("Choose Lock Screen designs", systemImage: "lock")
            }
        } header: {
            Text("Widgets")
        } footer: {
            Text("Select a preview for each size of the original Salat widget. Add named designs from the iOS gallery to keep different styles together.")
        }
    }

    private var notificationsSection: some View {
        Section {
            Toggle("Enable notifications", isOn: $settings.notificationsEnabled)
            if settings.notificationsEnabled {
                Toggle("Fajr", isOn: $settings.notifyFajr)
                Toggle("Dhuhr", isOn: $settings.notifyDhuhr)
                Toggle("Asr", isOn: $settings.notifyAsr)
                Toggle("Maghrib", isOn: $settings.notifyMaghrib)
                Toggle("Isha", isOn: $settings.notifyIsha)
            }
        } header: {
            Text("Notifications")
        } footer: {
            Text("With a location and notification access, Salat schedules alerts with the system sound for five days. Reopen Salat to refresh them.")
        }
    }

    // MARK: Small controls

    private func angleField(_ title: String, value: Binding<Double>) -> some View {
        HStack {
            Text(title)
            Spacer()
            TextField(title, value: value, format: .number)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(width: 80)
            Text("°").foregroundStyle(.secondary)
        }
    }

    private func offsetStepper(_ title: String, value: Binding<Int>) -> some View {
        Stepper(value: value, in: -30...30) {
            HStack {
                Text(title)
                Spacer()
                Text("\(value.wrappedValue > 0 ? "+" : "")\(value.wrappedValue) min")
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
    }
}

#Preview {
    SettingsView(settings: .constant(PrayerSettings()))
}

struct WidgetGallery: View {
    @State private var lock: Bool
    @State private var medium = false
    @State private var salatSize = 0
    @State private var entry = SalatEntry.sample
    @State private var designs = SharedStore.shared.designs
    private static let sampleCue = DailyCue.bundled.first

    init(lock: Bool = false) { _lock = State(initialValue: lock) }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 18) {
                Picker("Screen", selection: $lock) {
                    Text("Home Screen").tag(false)
                    Text("Lock Screen").tag(true)
                }.pickerStyle(.segmented)
                Text(lock
                     ? "Hold the Lock Screen, tap Customize, then tap the widget area and choose Awdah. Swipe to pick a design."
                     : "Hold the Home Screen, choose Edit → Add Widget and search for Awdah. Swipe to the design you want.")
                    .font(.subheadline)
                Text("Sample data · Prayer times are illustrative. iOS controls size and tint.")
                    .font(.caption).foregroundStyle(.secondary)
                if lock { lockGallery } else { homeGallery }
            }.padding().frame(maxWidth: 480)
        }
        .background(Color(.systemGroupedBackground))
        .onAppear { designs = SharedStore.shared.designs }
        .navigationTitle("Widgets")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder private var homeGallery: some View {
        Picker("Quran widget size", selection: $medium) {
            Text("Small").tag(false)
            Text("Medium").tag(true)
        }.pickerStyle(.segmented)
        let family: WidgetFamily = medium ? .systemMedium : .systemSmall
        let width: CGFloat = medium ? 338 : 158
        preview("Daily review", width, 158) { ReviewWidgetView(card: ReviewCard(day: Date(), title: "Daily review", detail: "Open Today", firmInHizb: 5, hizb: 1), previewFamily: family) }
        preview("Finish the ayah", width, 158) { OpeningView(cue: Self.sampleCue, previewFamily: family) }
        preview("Quran shortcuts · Medium", 338, 158) { ShortcutView(previewFamily: .systemMedium) }
        Picker("Salat size", selection: $salatSize) {
            Text("Small").tag(0)
            Text("Medium").tag(1)
            Text("Large").tag(2)
        }.pickerStyle(.segmented)
        Text("Original Salat widget").font(.headline)
        Text("Tap a prayer card to use it for that size. Named widgets stay independent.")
            .font(.footnote).foregroundStyle(.secondary)
        preview("Minimal Card", salatSize == 0 ? 158 : 338, salatSize == 2 ? 354 : 158) {
            MinimalCardWidgetView(entry: entry, previewFamily: [.systemSmall, .systemMedium, .systemLarge][salatSize])
        }
        if salatSize != 2 {
            let small = salatSize == 0
            let minimal = designs.chosen(lock: false, round: small) == nil
            Button(minimal ? "Using Minimal Card" : "Use Minimal Card") {
                designs.resetHome(small: small)
                saveDesigns()
            }.disabled(minimal)
        }
        ForEach(LockScreenWidgetStyle.allCases) { style in
            designButton(style)
        }
    }

    @ViewBuilder private var lockGallery: some View {
        Text("Tap a prayer preview to set the original Salat widget for that shape. Named widgets stay independent.")
            .font(.footnote).foregroundStyle(.secondary)
        ForEach(LockScreenWidgetStyle.allCases) { style in
            designButton(style)
        }
        preview("Daily review · Rectangular", 170, 76) {
            ReviewWidgetView(card: nil, previewFamily: .accessoryRectangular)
        }
        preview("Finish the ayah · Rectangular", 170, 76) {
            OpeningView(cue: Self.sampleCue, previewFamily: .accessoryRectangular)
        }
        preview("Quran shortcuts · Rectangular", 170, 76) { ShortcutView(previewFamily: .accessoryRectangular) }
        preview("Quran shortcuts · Circular", 76, 76) { ShortcutView(previewFamily: .accessoryCircular) }
        preview("Quran shortcuts · Inline", 190, 32) { ShortcutView(previewFamily: .accessoryInline) }
        Text("The original Salat widget follows its matching style in Salat settings.")
            .font(.footnote).foregroundStyle(.secondary)
    }

    private func saveDesigns() {
        SharedStore.shared.designs = designs
        WidgetCenter.shared.reloadTimelines(ofKind: "SalatWidget")
    }

    private func designButton(_ style: LockScreenWidgetStyle) -> some View {
        let round = style.naturalFamily == .circular
        let selected = designs.chosen(lock: lock, round: round) == style
        let title = lock ? style.displayName : style.title + (round ? " · Small" : " · Medium")
        return Button {
            designs.choose(style, lock: lock)
            saveDesigns()
        } label: {
            preview(title, lock ? (round ? 76 : 170) : (round ? 158 : 338), lock ? 76 : 158) {
                if lock {
                    PrayerDesign(entry: entry, style: style)
                } else {
                    PrayerHomeCard(entry: entry, style: style)
                }
            }
            .overlay(alignment: .topTrailing) {
                if selected {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.tint)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityValue(selected ? "Selected for Salat" : "Use for Salat")
    }

    private func preview<V: View>(_ title: String, _ width: CGFloat, _ height: CGFloat,
                                  @ViewBuilder content: @escaping () -> V) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.subheadline.weight(.semibold)).padding(.trailing, 26)
            GeometryReader { box in
                content()
                    .dynamicTypeSize(.medium)
                    .padding(lock ? 5 : 0)
                    .frame(width: width, height: height)
                    .background(lock ? Color.white.opacity(0.12) : Color(.secondarySystemGroupedBackground))
                    .clipShape(RoundedRectangle(cornerRadius: lock && width == height ? 38 : 20))
                    .scaleEffect(min(1, box.size.width / width))
                    .frame(width: box.size.width, height: height)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .frame(height: height).padding(.vertical, 12)
            .background(LinearGradient(colors: [Color(red: 0.08, green: 0.28, blue: 0.29),
                                                Color(red: 0.07, green: 0.12, blue: 0.23)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing))
            .clipShape(RoundedRectangle(cornerRadius: 24))
            .environment(\.colorScheme, .dark)
        }
    }
}
