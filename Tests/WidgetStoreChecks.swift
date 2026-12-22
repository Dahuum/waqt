import Foundation

@main
enum WidgetStoreChecks {
    static func main() {
        let suite = "Awdah.Test.\(UUID().uuidString)"
        let shared = UserDefaults(suiteName: suite)!
        defer { shared.removePersistentDomain(forName: suite) }
        let app = SharedStore(defaults: shared)
        let widget = SharedStore(defaults: shared)
        precondition(widget.coordinates == nil)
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
