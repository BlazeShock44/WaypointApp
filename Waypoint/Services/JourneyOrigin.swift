import CoreLocation
import Combine
import Foundation

@MainActor
final class JourneyOrigin: NSObject, ObservableObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var pending: CheckedContinuation<SelectedCoordinate, Error>?
    private var timeout: Task<Void, Never>?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
    }

    func current() async throws -> SelectedCoordinate {
        try await withCheckedThrowingContinuation { continuation in
            cancel()
            pending = continuation
            timeout = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(30)) } catch { return }
                self?.finish(.failure(CLError(.locationUnknown)))
            }
            if manager.authorizationStatus == .notDetermined {
                manager.requestWhenInUseAuthorization()
            } else {
                requestFix()
            }
        }
    }

    func cancel() { finish(.failure(CancellationError())) }

    private func requestFix() {
        guard pending != nil else { return }
        switch manager.authorizationStatus {
        case .authorizedAlways, .authorizedWhenInUse: manager.requestLocation()
        case .notDetermined: break
        default: finish(.failure(CLError(.denied)))
        }
    }

    private func finish(_ result: Result<SelectedCoordinate, Error>) {
        timeout?.cancel()
        timeout = nil
        manager.stopUpdatingLocation()
        pending?.resume(with: result)
        pending = nil
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in self.requestFix() }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let location = locations.last
        Task { @MainActor in
            guard let location, location.horizontalAccuracy >= 0,
                  abs(location.timestamp.timeIntervalSinceNow) < 60,
                  location.sourceInformation?.isSimulatedBySoftware != true else {
                self.finish(.failure(CLError(.locationUnknown)))
                return
            }
            self.finish(.success(SelectedCoordinate(location.coordinate)))
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in self.finish(.failure(error)) }
    }
}
