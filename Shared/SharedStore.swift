//
//  SharedStore.swift
//  SalatWidget — Shared
//
//  Thin wrapper over the App Group `UserDefaults` suite. This is the single
//  channel of communication between the main app (which computes/caches data)
//  and the widget extension (which reads it). No networking, 100% on-device.
//

import Foundation
import CryptoKit

/// App Group identity, shared by the app and widget entitlements.
enum AppGroup {
    static let identifier = "group.com.dahuum.salatwidget"
}

/// Read/write access to shared prayer settings and cached location.
struct SharedStore {

    /// Shared instance backed by the App Group suite.
    static let shared = SharedStore()

    private let defaults: UserDefaults

    private enum Keys {
        static let settings     = "prayer_settings"
        static let latitude     = "cached_latitude"
        static let longitude    = "cached_longitude"
        static let locationName = "cached_location_name"
    }

    /// Defaults to the App Group suite; falls back to `.standard` if the suite
    /// can't be created (e.g. App Group not yet provisioned in a fresh build).
    init(defaults: UserDefaults? = nil) {
        self.defaults = defaults ?? UserDefaults(suiteName: AppGroup.identifier) ?? .standard
    }

    // MARK: Settings

    var settings: PrayerSettings {
        get {
            guard
                let data = defaults.data(forKey: Keys.settings),
                let decoded = try? JSONDecoder().decode(PrayerSettings.self, from: data)
            else { return PrayerSettings() }
            return decoded
        }
        nonmutating set {
            if let data = try? JSONEncoder().encode(newValue) {
                defaults.set(data, forKey: Keys.settings)
            }
        }
    }

    // MARK: Cached location

    /// Last known coordinates, or `nil` if we've never resolved a location.
    var coordinates: (latitude: Double, longitude: Double)? {
        guard
            defaults.object(forKey: Keys.latitude) != nil,
            defaults.object(forKey: Keys.longitude) != nil
        else { return nil }
        return (defaults.double(forKey: Keys.latitude),
                defaults.double(forKey: Keys.longitude))
    }

    /// A friendly place name for display, defaulting to a generic label.
    var locationName: String {
        defaults.string(forKey: Keys.locationName) ?? "Current Location"
    }

    /// Cache resolved coordinates (and optionally a reverse-geocoded name).
    func setCoordinates(latitude: Double, longitude: Double, name: String?) {
        defaults.set(latitude, forKey: Keys.latitude)
        defaults.set(longitude, forKey: Keys.longitude)
        defaults.set(name, forKey: Keys.locationName)
    }

    func clearLocation() {
        for key in [Keys.latitude, Keys.longitude, Keys.locationName] {
            defaults.removeObject(forKey: key)
        }
    }
}

/// Only an optional display label crosses the sandbox boundary.
struct ReviewCard: Codable, Equatable {
    static let kind = "AwdahReview"
    let day: Date
    let title: String
    let detail: String
    var firmInHizb: Int? = nil
    var hizb: Int? = nil
}

extension SharedStore {
    func reviewCard(on date: Date, calendar: Calendar = .current) -> ReviewCard? {
        guard let data = defaults.data(forKey: ReviewCard.kind),
              let card = try? JSONDecoder().decode(ReviewCard.self, from: data),
              calendar.isDate(card.day, inSameDayAs: date) else { return nil }
        return card
    }

    @discardableResult
    func setReviewCard(_ card: ReviewCard?) -> Bool {
        guard let card else {
            guard defaults.object(forKey: ReviewCard.kind) != nil else { return false }
            defaults.removeObject(forKey: ReviewCard.kind)
            return true
        }
        guard reviewCard(on: card.day) != card,
              let data = try? JSONEncoder().encode(card) else { return false }
        defaults.set(data, forKey: ReviewCard.kind)
        return true
    }
}

/// The widget's public corpus excerpt, independent of the user's progress.
struct DailyCue {
    let verse: Int
    let reference: String
    let opening: String

    static let bundled = Bundle.main.url(forResource: "WarshCues", withExtension: "tsv")
        .flatMap { try? Data(contentsOf: $0) }.map(verified) ?? []

    static func verified(_ bytes: Data) -> [DailyCue] {
        let digest = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
        guard digest == "b94a334d7ad00d42af34d752b536fd75482cdf05a3e8d7fdaf4c62b0528b2022",
              let text = String(data: bytes, encoding: .utf8) else { return [] }
        let cues = parse(text)
        return cues.count == 480 ? cues : []
    }

    static func parse(_ text: String) -> [DailyCue] {
        text.split(separator: "\n").compactMap { line in
            let fields = line.split(separator: "\t")
            guard fields.count == 3, let id = Int(fields[0]), (1...6214).contains(id) else { return nil }
            return DailyCue(verse: id, reference: String(fields[1]), opening: String(fields[2]))
        }
    }

    static func index(on date: Date, calendar: Calendar = .current) -> Int {
        // Walk the 480 thumns in steps of 17, coprime to 480.
        var civil = Calendar(identifier: .gregorian)
        civil.timeZone = calendar.timeZone
        let epoch = civil.date(from: DateComponents(year: 2026, month: 1, day: 1))!
        let day = civil.dateComponents([.day], from: epoch, to: civil.startOfDay(for: date)).day ?? 0
        return ((day % 480 + 480) * 17) % 480
    }
}

extension SharedStore {
    var designs: SalatDesigns {
        get {
            if let bytes = defaults.data(forKey: "salat.designs.v1"),
               let saved = try? JSONDecoder().decode(SalatDesigns.self, from: bytes) {
                return saved
            }
            return SalatDesigns(legacy: settings.lockScreenStyle)
        }
        nonmutating set {
            if let bytes = try? JSONEncoder().encode(newValue) {
                defaults.set(bytes, forKey: "salat.designs.v1")
            }
        }
    }
}
