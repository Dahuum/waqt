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
            HStack {
                Spacer()
                PrayerDesign(entry: .sample, style: settings.lockScreenStyle)
                    .frame(width: settings.lockScreenStyle.naturalFamily == .circular ? 70 : 170, height: 76)
                    .padding(8)
                    .background(Color(red: 0.06, green: 0.18, blue: 0.21))
                    .clipShape(RoundedRectangle(cornerRadius: 20))
                    .environment(\.colorScheme, .dark)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Sample " + settings.lockScreenStyle.title)
                Spacer()
            }
            Picker("Original Salat widget", selection: $settings.lockScreenStyle) {
                ForEach(LockScreenWidgetStyle.allCases) { style in
                    Text(style.displayName).tag(style)
                }
            }
        } header: {
            Text("Widgets")
        } footer: {
            Text("The preview uses sample times. This setting only affects the original Salat Lock Screen widget. Add named designs from the iOS gallery to keep different styles together.")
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
        preview("Daily review", width, 158) { ReviewWidgetView(card: nil, previewFamily: family) }
        preview("Finish the ayah", width, 158) { OpeningView(cue: Self.sampleCue, previewFamily: family) }
        preview("Quran shortcuts · Medium", 338, 158) { ShortcutView(previewFamily: .systemMedium) }
        Picker("Salat size", selection: $salatSize) {
            Text("Small").tag(0)
            Text("Medium").tag(1)
            Text("Large").tag(2)
        }.pickerStyle(.segmented)
        preview("Salat", salatSize == 0 ? 158 : 338, salatSize == 2 ? 354 : 158) {
            MinimalCardWidgetView(entry: entry, previewFamily: [.systemSmall, .systemMedium, .systemLarge][salatSize])
        }
        ForEach(LockScreenWidgetStyle.allCases) { style in
            let small = style.naturalFamily == .circular
            preview(style.title + (small ? " · Small" : " · Medium"), small ? 158 : 338, 158) {
                PrayerHomeCard(entry: entry, style: style)
            }
        }
    }

    @ViewBuilder private var lockGallery: some View {
        ForEach(LockScreenWidgetStyle.allCases) { style in
            preview(style.displayName, style.naturalFamily == .circular ? 76 : 170, 76) {
                PrayerDesign(entry: entry, style: style)
            }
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

    private func preview<V: View>(_ title: String, _ width: CGFloat, _ height: CGFloat,
                                  @ViewBuilder content: @escaping () -> V) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.subheadline.weight(.semibold))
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
