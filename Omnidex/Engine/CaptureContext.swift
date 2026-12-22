import Foundation
import CoreLocation

/// 捕捉當下的情境，給屬性與稀有度引擎使用。
struct CaptureContext: Sendable {
    var date: Date
    var latitude: Double?
    var longitude: Double?
    /// nil 代表沒有天氣資料
    var isRaining: Bool?
    /// 200 公尺內從未捕捉過物靈
    var isNewPlace: Bool
    /// 第一次捕捉到這一類物品
    var isFirstOfLabel: Bool
    var weather: WeatherKind? = nil
    var placeName: String? = nil

    var hour: Int { Calendar.current.component(.hour, from: date) }
    var isNight: Bool { hour >= 22 || hour < 5 }
    var isNoon: Bool { (11..<14).contains(hour) }

    /// 用既有圖鑑判斷「新地點」與「第一次拍到這一類」。
    static func make(
        date: Date,
        location: CLLocation?,
        label: String,
        existing: [(label: String, latitude: Double?, longitude: Double?)],
        weather: WeatherKind? = nil,
        placeName: String? = nil
    ) -> CaptureContext {
        let isFirst = !existing.contains { $0.label == label }

        var isNewPlace = false
        if let location {
            isNewPlace = !existing.contains { item in
                guard let lat = item.latitude, let lon = item.longitude else { return false }
                return CLLocation(latitude: lat, longitude: lon).distance(from: location) < 200
            }
        }

        return CaptureContext(
            date: date,
            latitude: location?.coordinate.latitude,
            longitude: location?.coordinate.longitude,
            isRaining: weather?.isRaining,
            isNewPlace: isNewPlace,
            isFirstOfLabel: isFirst,
            weather: weather,
            placeName: placeName
        )
    }
}
