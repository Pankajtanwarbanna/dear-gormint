import CoreLocation
import Foundation

@MainActor
final class LocationRecorder: NSObject, @preconcurrency CLLocationManagerDelegate {
    enum Status: Equatable {
        case waitingForPermission
        case recording
        case denied
        case unavailable(String)
    }

    private let manager = CLLocationManager()
    private var onLocation: ((CLLocation) -> Void)?
    private var onStatus: ((Status) -> Void)?

    override init() {
        super.init()
        manager.delegate = self
        manager.activityType = .otherNavigation
        manager.desiredAccuracy = kCLLocationAccuracyBestForNavigation
        manager.distanceFilter = kCLDistanceFilterNone
        manager.pausesLocationUpdatesAutomatically = false
        manager.allowsBackgroundLocationUpdates = false
    }

    func start(
        onLocation: @escaping (CLLocation) -> Void,
        onStatus: @escaping (Status) -> Void
    ) {
        self.onLocation = onLocation
        self.onStatus = onStatus

        guard CLLocationManager.locationServicesEnabled() else {
            onStatus(.unavailable("Location Services are disabled."))
            return
        }

        switch manager.authorizationStatus {
        case .notDetermined:
            onStatus(.waitingForPermission)
            manager.requestWhenInUseAuthorization()
        case .authorizedAlways, .authorizedWhenInUse:
            beginUpdates()
        case .restricted, .denied:
            onStatus(.denied)
        @unknown default:
            onStatus(.unavailable("Unknown location authorization state."))
        }
    }

    func stop() {
        manager.stopUpdatingLocation()
        onLocation = nil
        onStatus = nil
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        switch manager.authorizationStatus {
        case .authorizedAlways, .authorizedWhenInUse:
            beginUpdates()
        case .restricted, .denied:
            onStatus?(.denied)
        case .notDetermined:
            onStatus?(.waitingForPermission)
        @unknown default:
            onStatus?(.unavailable("Unknown location authorization state."))
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let now = Date()
        for location in locations where
            location.horizontalAccuracy >= 0
            && location.horizontalAccuracy <= 100
            && abs(location.timestamp.timeIntervalSince(now)) <= 10 {
            onLocation?(location)
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        let locationError = error as? CLError
        guard locationError?.code != .locationUnknown else { return }
        onStatus?(.unavailable(error.localizedDescription))
    }

    private func beginUpdates() {
        manager.startUpdatingLocation()
        onStatus?(.recording)
    }
}
