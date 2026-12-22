//
//  LocationManager.swift
//  SalatWidget — App
//
//  CoreLocation wrapper. Requests when-in-use permission, resolves the current
//  coordinates once, reverse-geocodes a friendly name, and caches everything to
//  the shared App Group so the widget can compute times on its own.
//

import Foundation
import CoreLocation
import WidgetKit
import UserNotifications

@MainActor
final class LocationManager: NSObject, ObservableObject {

    @Published var authorizationStatus: CLAuthorizationStatus = .notDetermined
    @Published var coordinate: CLLocationCoordinate2D?
    @Published private(set) var locating = false
    @Published private(set) var failed = false
    @Published var locationName: String = SharedStore.shared.locationName

    private let manager = CLLocationManager()
    private let geocoder = CLGeocoder()

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
        authorizationStatus = manager.authorizationStatus

        // Seed from cache so the UI has something before the first fix.
        if allowed, let cached = SharedStore.shared.coordinates {
            coordinate = CLLocationCoordinate2D(latitude: cached.latitude,
                                                longitude: cached.longitude)
        }
    }

    private var allowed: Bool {
        manager.authorizationStatus == .authorizedWhenInUse || manager.authorizationStatus == .authorizedAlways
    }

    private func clearLocation() {
        geocoder.cancelGeocode()
        locating = false
        failed = false
        coordinate = nil
        locationName = "Current Location"
        SharedStore.shared.clearLocation()
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// Ask for permission (no-op if already decided) and request a fresh fix.
    func requestPermission() {
        switch manager.authorizationStatus {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            refresh()
        default:
            break
        }
    }

    /// Explicitly request a one-shot location update.
    func refresh() {
        guard allowed, !locating else { return }
        locating = true
        failed = false
        manager.requestLocation()
    }

    private func cache(latitude: Double, longitude: Double) {
        guard allowed else { return }
        locating = false
        failed = false
        locationName = "Current Location"
        coordinate = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
        SharedStore.shared.setCoordinates(latitude: latitude, longitude: longitude, name: nil)
        // The widget can now recompute from the new cached coordinates.
        WidgetCenter.shared.reloadAllTimelines()

        // Best-effort reverse geocode for a nicer display name.
        let location = CLLocation(latitude: latitude, longitude: longitude)
        geocoder.cancelGeocode()
        geocoder.reverseGeocodeLocation(location) { [weak self] placemarks, _ in
            guard let self, let place = placemarks?.first else { return }
            let name = place.locality ?? place.administrativeArea ?? place.country ?? "Current Location"
            Task { @MainActor in
                guard self.allowed, self.coordinate?.latitude == latitude,
                      self.coordinate?.longitude == longitude else { return }
                self.locationName = name
                SharedStore.shared.setCoordinates(latitude: latitude, longitude: longitude, name: name)
                WidgetCenter.shared.reloadAllTimelines()
            }
        }
    }
}

// CLLocationManagerDelegate callbacks arrive on the main thread for a main-actor
// manager; we hop explicitly to satisfy the compiler's isolation checks.
extension LocationManager: CLLocationManagerDelegate {

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            self.authorizationStatus = status
            if status == .authorizedWhenInUse || status == .authorizedAlways {
                self.refresh()
            } else {
                self.clearLocation()
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager,
                                     didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        let latitude = location.coordinate.latitude
        let longitude = location.coordinate.longitude
        Task { @MainActor in self.cache(latitude: latitude, longitude: longitude) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager,
                                     didFailWithError error: Error) {
        Task { @MainActor in
            self.locating = false
            self.failed = self.allowed
        }
    }
}
