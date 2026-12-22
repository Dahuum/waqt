//
//  ContentView.swift
//  SalatWidget — App
//
//  Main screen: shows the next prayer with a live countdown and today's full
//  schedule. Location is resolved via LocationManager; settings live in a sheet.
//

import SwiftUI
import WidgetKit
import CoreLocation
import UserNotifications

struct ContentView: View {

    @StateObject private var location = LocationManager()
    @State private var settings = SharedStore.shared.settings
    @State private var today: DailyPrayerTimes?
    @State private var showingSettings = false
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        NavigationStack {
            Group {
                if location.coordinate == nil {
                    locationPrompt
                } else if let today {
                    schedule(today)
                } else {
                    ContentUnavailableCompat(title: "Times unavailable", systemImage: "clock",
                        message: "Check your calculation method and local prayer schedule.") {
                        Button("Settings") { showingSettings = true }
                    }
                }
            }
            .navigationTitle("Salat")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingSettings = true
                    } label: {
                        Image(systemName: "gearshape")
                    }
                }
            }
            .sheet(isPresented: $showingSettings) {
                SettingsView(settings: $settings)
            }
        }
        .onAppear {
            location.refresh()
            recompute()
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active { recompute() }
        }
        .onChange(of: location.coordinate?.latitude) { _ in recompute() }
        .onChange(of: location.coordinate?.longitude) { _ in recompute() }
        .onChange(of: settings) { _ in
            SharedStore.shared.settings = settings
            recompute()
            WidgetCenter.shared.reloadAllTimelines()
        }
        .task(id: reminderInputs) {
            guard scenePhase == .active else { return }
            guard settings.notificationsEnabled, location.coordinate != nil else {
                UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
                return
            }
            if settings.notificationsEnabled {
                guard await NotificationManager.shared.requestAuthorization() else { return }
            }
            guard !Task.isCancelled else { return }
            if let c = location.coordinate {
                NotificationManager.shared.reschedule(using: settings,
                                                      latitude: c.latitude,
                                                      longitude: c.longitude)
            }
        }
    }

    private struct ReminderInputs: Equatable {
        let settings: PrayerSettings
        let latitude: Double?
        let longitude: Double?
        let phase: ScenePhase
    }

    private var reminderInputs: ReminderInputs {
        ReminderInputs(settings: settings, latitude: location.coordinate?.latitude,
                       longitude: location.coordinate?.longitude, phase: scenePhase)
    }

    // MARK: Subviews

    @ViewBuilder private var locationPrompt: some View {
        if location.locating {
            ProgressView("Finding your location…")
        } else if location.authorizationStatus == .denied || location.authorizationStatus == .restricted {
            ContentUnavailableCompat(title: "Location is off", systemImage: "location.slash",
                message: "Allow location while using Awdah for Salat and its widgets. Quran review works without it.") {
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }.buttonStyle(.borderedProminent)
            }
        } else {
            ContentUnavailableCompat(
                title: location.failed ? "Couldn’t find your location" : "Prayer times near you",
                systemImage: "location",
                message: "Awdah calculates times on this device, shares your location with its widgets and asks Apple for your city name."
            ) {
                Button(location.failed ? "Try again" : "Use My Location") { location.requestPermission() }
                    .buttonStyle(.borderedProminent)
            }
        }
    }

    private func schedule(_ daily: DailyPrayerTimes) -> some View {
        List {
            Section {
                nextPrayerHeader
            }
            Section("Today — \(location.locationName)") {
                ForEach(daily.times) { pt in
                    HStack {
                        Text(pt.prayer.displayName)
                            .fontWeight(pt.prayer == nextPrayer?.prayer ? .semibold : .regular)
                        Spacer()
                        Text(pt.date, style: .time)
                            .foregroundStyle(pt.date < Date() ? .secondary : .primary)
                            .monospacedDigit()
                    }
                }
            }
        }
    }

    @ViewBuilder private var nextPrayerHeader: some View {
        if let next = nextPrayer {
            VStack(alignment: .leading, spacing: 4) {
                Text("Next: \(next.prayer.displayName)")
                    .font(.title2).fontWeight(.semibold)
                Text(next.date, style: .timer)
                    .font(.largeTitle).monospacedDigit()
                    .foregroundStyle(.tint)
            }
            .padding(.vertical, 4)
        }
    }

    private var nextPrayer: PrayerTime? {
        guard let c = location.coordinate else { return nil }
        return PrayerTimeService.nextPrayer(after: Date(),
                                            latitude: c.latitude,
                                            longitude: c.longitude,
                                            settings: settings)
    }

    private func recompute() {
        guard let c = location.coordinate else { today = nil; return }
        today = PrayerTimeService.dailyTimes(for: Date(),
                                             latitude: c.latitude,
                                             longitude: c.longitude,
                                             settings: settings)
    }
}

/// Small compatibility shim so we get a nice empty state on iOS 16
/// (ContentUnavailableView is iOS 17+).
private struct ContentUnavailableCompat<Actions: View>: View {
    let title: String
    let systemImage: String
    let message: String
    @ViewBuilder var actions: () -> Actions

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.system(size: 44))
                .foregroundStyle(.secondary)
            Text(title).font(.headline)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            actions()
                .padding(.top, 4)
        }
        .padding()
    }
}

#Preview {
    ContentView()
}
