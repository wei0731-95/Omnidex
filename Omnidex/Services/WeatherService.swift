import Foundation
import CoreLocation
import MapKit

/// Open-Meteo 免費天氣 API（免金鑰）。只送出四捨五入到小數兩位的大略座標。
enum WeatherService {
    struct Response: Decodable {
        struct Current: Decodable {
            var weather_code: Int
            var temperature_2m: Double?
        }
        var current: Current
    }

    static func current(at location: CLLocation, timeout: TimeInterval = 3) async -> WeatherKind? {
        let lat = (location.coordinate.latitude * 100).rounded() / 100
        let lon = (location.coordinate.longitude * 100).rounded() / 100
        var components = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        components.queryItems = [
            URLQueryItem(name: "latitude", value: String(lat)),
            URLQueryItem(name: "longitude", value: String(lon)),
            URLQueryItem(name: "current", value: "weather_code,temperature_2m"),
        ]
        guard let url = components.url else { return nil }
        var request = URLRequest(url: url)
        request.timeoutInterval = timeout
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
            let decoded = try JSONDecoder().decode(Response.self, from: data)
            return WeatherKind(wmoCode: decoded.current.weather_code)
        } catch {
            return nil
        }
    }
}

/// 反查地點名稱（MapKit，本機與 Apple 服務）
@MainActor
enum PlaceNamer {
    static func name(for location: CLLocation) async -> String? {
        guard let request = MKReverseGeocodingRequest(location: location) else { return nil }
        do {
            let items = try await request.mapItems
            guard let item = items.first else { return nil }
            if let name = item.name, !name.isEmpty { return name }
            return item.address?.shortAddress ?? item.addressRepresentations?.cityName
        } catch {
            return nil
        }
    }
}
