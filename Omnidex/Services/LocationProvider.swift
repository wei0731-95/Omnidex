import CoreLocation

/// 捕捉時取一次目前位置；拿不到（拒絕授權、逾時）就回傳 nil，不擋住捕捉流程。
@MainActor
final class LocationProvider {
    private let manager = CLLocationManager()

    func currentLocation(timeout: Duration = .seconds(3)) async -> CLLocation? {
        switch manager.authorizationStatus {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .denied, .restricted:
            return nil
        default:
            break
        }

        return await withTaskGroup(of: CLLocation?.self) { group in
            group.addTask {
                do {
                    for try await update in CLLocationUpdate.liveUpdates() {
                        if let location = update.location { return location }
                    }
                } catch {}
                return nil
            }
            group.addTask {
                try? await Task.sleep(for: timeout)
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
    }
}
