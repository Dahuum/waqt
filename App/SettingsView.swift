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
    private typealias Size = GalleryItem.Size
    private struct Selection: Identifiable {
        let item: GalleryItem
        let size: Size
        var id: String { item.id + size.rawValue }
    }
    @State private var lock: Bool
    @State private var category = 0
    @State private var query = ""
    @State private var selection: Selection?
    @State private var sample = SalatEntry.sample
    private var arabic: Bool { locale.language.languageCode?.identifier == "ar" }
    private var entry: SalatEntry {
        var result = sample
        if arabic { result.locationName = "الدار البيضاء" }
        return result
    }
    private var exampleCue: DailyCue? {
        guard arabic, let cue = Self.sampleCue else { return Self.sampleCue }
        let surah = Passage.surah(cue.verse)
        let number = cue.verse - MushafIndex.surahs[surah] + 1
        return DailyCue(verse: cue.verse, reference: "\(MushafIndex.arabic[surah]) \(number)", opening: cue.opening)
    }
    @State private var designs = SharedStore.shared.designs
    @AppStorage("widgetGallery.language") private var language = ""
    @Environment(\.locale) private var systemLocale
    @Environment(\.layoutDirection) private var direction
    @Environment(\.dynamicTypeSize) private var typeSize
    private static let sampleCue = DailyCue.bundled.first

    init(lock: Bool = false) { _lock = State(initialValue: lock) }

    private var locale: Locale { language.isEmpty ? systemLocale : Locale(identifier: language) }
    private var layout: LayoutDirection { language.isEmpty ? direction : language == "ar" ? .rightToLeft : .leftToRight }

    var body: some View {
        gallery
            .sheet(item: $selection) { choice in
                detail(choice).environment(\.locale, locale).environment(\.layoutDirection, layout)
            }
            .environment(\.locale, locale)
            .environment(\.layoutDirection, layout)
    }

    private var gallery: some View {
        let matches = GalleryItem.all.filter { item in
            (category == 0 || (category == 1) == item.quran) && item.matches(query)
        }
        let sizes: [Size] = lock ? [.rectangle, .circle, .inline] : [.small, .medium, .large]
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 18) {
                Picker("Screen", selection: $lock) {
                    Text("Home Screen").tag(false)
                    Text("Lock Screen").tag(true)
                }.pickerStyle(.segmented)
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Search widgets", text: $query)
                        .autocorrectionDisabled().submitLabel(.search)
                    if !query.isEmpty {
                        Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }
                            .accessibilityLabel("Clear search")
                    }
                }
                .padding(.horizontal, 14).frame(minHeight: 44)
                .background(Color(.secondarySystemGroupedBackground), in: Capsule())
                Picker("Category", selection: $category) {
                    Text("All").tag(0)
                    Text("Quran").tag(1)
                    Text("Salat").tag(2)
                }.pickerStyle(.segmented)
                if !matches.contains(where: { item in sizes.contains(where: item.supports) }) {
                    VStack(spacing: 12) {
                        Image(systemName: "magnifyingglass").font(.title2)
                        Text("No matching widgets").font(.headline)
                        Button("Show all widgets") { query = ""; category = 0 }
                    }.frame(maxWidth: .infinity).padding()
                }
                ForEach(sizes, id: \.self) { size in
                    let items = matches.filter { $0.supports(size) }
                    if !items.isEmpty {
                        section(size, items: items)
                    }
                }
                Text("Sample data · Prayer times are illustrative. iOS controls size and tint.")
                    .font(.caption).foregroundStyle(.secondary)
            }.padding().frame(maxWidth: 780).frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.immediately)
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Widgets")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Picker("Preview language", selection: $language) {
                        Text("System").tag("")
                        Text(verbatim: "العربية").tag("ar")
                        Text(verbatim: "English").tag("en")
                        Text(verbatim: "Français").tag("fr")
                    }
                } label: { Image(systemName: "globe").accessibilityLabel("Preview language") }
            }
        }
    }

    private func section(_ size: Size, items: [GalleryItem]) -> some View {
        let wide = size == .medium || size == .large
        let minimum: CGFloat = wide ? 330 : typeSize.isAccessibilitySize ? 240 : 148
        return VStack(alignment: .leading, spacing: 12) {
            Text(LocalizedStringKey(size.rawValue)).font(.title3.bold())
            LazyVGrid(columns: [GridItem(.adaptive(minimum: minimum), spacing: 14, alignment: .top)], spacing: 20) {
                ForEach(items) { item in
                    Button { selection = Selection(item: item, size: size) } label: {
                        VStack(spacing: 8) {
                            preview(item, size)
                            HStack(spacing: 4) {
                                if selected(item, size) {
                                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.teal)
                                }
                                Text(LocalizedStringKey(item.name)).font(.subheadline.weight(.medium))
                                    .multilineTextAlignment(.center)
                            }
                        }.contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(LocalizedStringKey(item.name)) + Text(" · ") + Text(LocalizedStringKey(size.rawValue)))
                    .accessibilityAddTraits(selected(item, size) ? .isSelected : [])
                }
            }
        }
    }

    private func selected(_ item: GalleryItem, _ size: Size) -> Bool {
        let current = designs.chosen(lock: size.lock, round: size == .small || size == .circle)
        switch item {
        case .design(let style): return style == current
        case .minimal: return size != .large && current == nil
        default: return false
        }
    }

    private func detail(_ choice: Selection) -> some View {
        let item = choice.item
        let size = choice.size
        return NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    preview(item, size).frame(maxWidth: size == .small ? 200 : 370).frame(maxWidth: .infinity)
                    Text(LocalizedStringKey(item.name)).font(.title2.bold())
                    Label(LocalizedStringKey(size.rawValue), systemImage: size.lock ? "lock" : "iphone")
                        .font(.subheadline).foregroundStyle(.secondary)
                    Text("How to add").font(.headline)
                    if size.lock {
                        Text("Touch and hold the Lock Screen. Choose Customize, then Lock Screen.")
                        if size == .inline { Text("Tap the date above the clock.") }
                        else { Text("Tap the widget area below the clock.") }
                    } else {
                        Text("Touch and hold the Home Screen. Tap Edit, then Add Widget.")
                    }
                    if item == .minimal {
                        Text("Find Awdah, choose Salat and select this size.")
                    } else {
                        Text("Find Awdah and choose this widget by name.")
                    }
                    if !item.quran && size != .large {
                        Divider()
                        Button {
                            if case .design(let style) = item { designs.choose(style, lock: size.lock) }
                            else { designs.resetHome(small: size == .small) }
                            SharedStore.shared.designs = designs
                            WidgetCenter.shared.reloadTimelines(ofKind: "SalatWidget")
                        } label: {
                            if selected(item, size) {
                                Label("Selected for Salat", systemImage: "checkmark.circle.fill").frame(maxWidth: .infinity)
                            } else {
                                Text("Use for Salat").frame(maxWidth: .infinity)
                            }
                        }.buttonStyle(.borderedProminent).disabled(selected(item, size))
                        Text("Changes only the original Salat widget for this size. Named widgets keep their own design.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    Text("Sample data · Prayer times are illustrative. iOS controls size and tint.")
                        .font(.caption).foregroundStyle(.secondary)
                }.padding(22).frame(maxWidth: 500)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle(size.lock ? Text("Lock Screen") : Text("Home Screen"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { selection = nil } }
        }
    }

    private func preview(_ item: GalleryItem, _ size: Size) -> some View {
        let width: CGFloat = size.lock ? 184 : size == .small ? 168 : 354
        let height: CGFloat = size.lock ? (size == .inline ? 54 : 100) : size == .large ? 370 : 168
        let shape = RoundedRectangle(cornerRadius: size.lock ? 19 : 24, style: .continuous)
        return GeometryReader { box in
            let scale = min(box.size.width / width, box.size.height / height)
            rendering(item, size)
                .dynamicTypeSize(.medium)
                .frame(width: width, height: height)
                .clipShape(shape)
                .overlay(shape.strokeBorder(.primary.opacity(0.07), lineWidth: 1))
                .shadow(color: .black.opacity(0.09), radius: 5, y: 3)
                .scaleEffect(scale)
                .frame(width: box.size.width, height: box.size.height)
        }
        .aspectRatio(width / height, contentMode: .fit)
        .allowsHitTesting(false).accessibilityHidden(true)
    }

    @ViewBuilder private func rendering(_ item: GalleryItem, _ size: Size) -> some View {
        if size.lock {
            ZStack {
                LinearGradient(colors: [Color(red: 0.12, green: 0.34, blue: 0.35),
                                        Color(red: 0.06, green: 0.12, blue: 0.21)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                if size == .circle {
                    widget(item, family: .accessoryCircular).frame(width: 72, height: 72)
                } else if size == .inline {
                    widget(item, family: .accessoryInline).font(.caption.bold())
                } else {
                    widget(item, family: .accessoryRectangular).frame(width: 160, height: 76)
                }
            }.environment(\.colorScheme, .dark).foregroundStyle(.white)
        } else {
            widget(item, family: size == .large ? .systemLarge : size == .medium ? .systemMedium : .systemSmall)
        }
    }

    @ViewBuilder private func widget(_ item: GalleryItem, family: WidgetFamily) -> some View {
        switch item {
        case .review:
            ReviewWidgetView(card: ReviewCard(day: Date(), title: "Al-Fatiha 1 – Al-Baqara 15",
                detail: "Juz 1 · Hizb 1", firmInHizb: 5, hizb: 1), previewFamily: family)
        case .opening: OpeningView(cue: exampleCue, previewFamily: family)
        case .shortcuts: ShortcutView(previewFamily: family)
        case .minimal: MinimalCardWidgetView(entry: entry, previewFamily: family)
        case .design(let style):
            if family == .accessoryCircular || family == .accessoryRectangular {
                PrayerDesign(entry: entry, style: style)
            } else { PrayerHomeCard(entry: entry, style: style) }
        }
    }
}
