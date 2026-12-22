import SwiftUI

// MARK: - 元素：決定相剋

/// 六種元素。相剋循環：火 → 風 → 雷 → 水 → 火；光與暗互剋。
enum Element: String, Codable, CaseIterable, Identifiable, Sendable {
    case fire, water, thunder, wind, light, dark

    var id: String { rawValue }

    var displayName: LocalizedStringResource {
        switch self {
        case .fire: "火"
        case .water: "水"
        case .thunder: "雷"
        case .wind: "風"
        case .light: "光"
        case .dark: "暗"
        }
    }

    var name: String { String(localized: displayName) }

    var color: Color {
        switch self {
        case .fire: Color(hex: 0xFF7A59)
        case .water: Color(hex: 0x56A8FF)
        case .thunder: Color(hex: 0xFFD54A)
        case .wind: Color(hex: 0x6FE0B0)
        case .light: Color(hex: 0xFFE7A0)
        case .dark: Color(hex: 0xB394FF)
        }
    }

    /// 深色調，用在漸層底
    var deepColor: Color {
        switch self {
        case .fire: Color(hex: 0x5A1E2A)
        case .water: Color(hex: 0x14335E)
        case .thunder: Color(hex: 0x4A3A12)
        case .wind: Color(hex: 0x123F3A)
        case .light: Color(hex: 0x4D4024)
        case .dark: Color(hex: 0x2C1B55)
        }
    }

    var symbol: String {
        switch self {
        case .fire: "flame.fill"
        case .water: "drop.fill"
        case .thunder: "bolt.fill"
        case .wind: "wind"
        case .light: "sun.max.fill"
        case .dark: "moon.stars.fill"
        }
    }

    /// 給 Image Playground 的英文風格描述
    var artPrompt: String {
        switch self {
        case .fire: "warm fiery orange"
        case .water: "cool watery blue"
        case .thunder: "electric yellow sparks"
        case .wind: "breezy mint green"
        case .light: "soft glowing golden light"
        case .dark: "mysterious purple night"
        }
    }

    /// 這個元素在循環中剋制的對象
    var beats: Element {
        switch self {
        case .fire: .wind
        case .wind: .thunder
        case .thunder: .water
        case .water: .fire
        case .light: .dark
        case .dark: .light
        }
    }

    /// 以此元素攻擊 `defender` 時的傷害倍率。
    func multiplier(against defender: Element) -> Double {
        if beats == defender { return 1.5 }          // 光暗互剋也走這條
        if defender.beats == self { return 0.75 }
        return 1.0
    }
}

// MARK: - 材質：決定能力傾向與弱點

enum Material: String, Codable, CaseIterable, Identifiable, Sendable {
    case metal, fabric, paperWood, plastic, glassCeramic, food, plant, electronic

    var id: String { rawValue }

    var displayName: LocalizedStringResource {
        switch self {
        case .metal: "金屬"
        case .fabric: "布織"
        case .paperWood: "紙木"
        case .plastic: "塑膠"
        case .glassCeramic: "玻璃陶瓷"
        case .food: "食物"
        case .plant: "植物"
        case .electronic: "電子"
        }
    }

    var name: String { String(localized: displayName) }

    /// 技能卡上的單字縮寫，例如「啪嗒連擊・布」
    var shortName: LocalizedStringResource {
        switch self {
        case .metal: "金"
        case .fabric: "布"
        case .paperWood: "木"
        case .plastic: "塑"
        case .glassCeramic: "瓷"
        case .food: "食"
        case .plant: "植"
        case .electronic: "電"
        }
    }

    var symbol: String {
        switch self {
        case .metal: "gearshape.fill"
        case .fabric: "tshirt.fill"
        case .paperWood: "book.closed.fill"
        case .plastic: "waterbottle.fill"
        case .glassCeramic: "cup.and.saucer.fill"
        case .food: "fork.knife"
        case .plant: "leaf.fill"
        case .electronic: "headphones"
        }
    }

    /// 被這個元素打中時受傷 ×1.25
    var weakness: Element {
        switch self {
        case .metal: .thunder
        case .fabric, .paperWood, .plastic, .plant: .fire
        case .glassCeramic: .wind
        case .food: .dark
        case .electronic: .water
        }
    }

    /// 能力值傾向（HP、攻擊、防禦、速度的倍率）
    var statBias: (hp: Double, attack: Double, defense: Double, speed: Double) {
        switch self {
        case .metal:        (1.0, 0.9, 1.4, 0.8)
        case .fabric:       (0.9, 0.9, 0.8, 1.4)
        case .paperWood:    (0.8, 1.3, 0.7, 1.0)
        case .plastic:      (1.0, 1.0, 1.0, 1.0)
        case .glassCeramic: (0.8, 1.4, 0.6, 1.0)
        case .food:         (1.4, 0.9, 0.9, 0.8)
        case .plant:        (1.2, 0.8, 1.0, 0.9)
        case .electronic:   (0.9, 1.3, 0.9, 1.1)
        }
    }

    var traitName: LocalizedStringResource {
        switch self {
        case .metal: "高防禦"
        case .fabric: "高速度"
        case .paperWood: "高特攻、低防"
        case .plastic: "均衡"
        case .glassCeramic: "高攻、極脆"
        case .food: "高血量"
        case .plant: "回復技能"
        case .electronic: "高特攻"
        }
    }

    /// 這種材質較容易帶出的元素（屬性引擎會加權）
    var elementAffinity: Element {
        switch self {
        case .metal: .light
        case .fabric: .wind
        case .paperWood: .dark
        case .plastic: .water
        case .glassCeramic: .light
        case .food: .fire
        case .plant: .water
        case .electronic: .thunder
        }
    }
}

// MARK: - 稀有度

enum Rarity: String, Codable, CaseIterable, Comparable, Identifiable, Sendable {
    case common, rare, epic, legendary

    var id: String { rawValue }

    init(score: Int) {
        switch score {
        case 80...: self = .legendary
        case 60..<80: self = .epic
        case 40..<60: self = .rare
        default: self = .common
        }
    }

    var displayName: LocalizedStringResource {
        switch self {
        case .common: "普通"
        case .rare: "稀有"
        case .epic: "史詩"
        case .legendary: "傳說"
        }
    }

    var name: String { String(localized: displayName) }

    var color: Color {
        switch self {
        case .common: Color(hex: 0xB8C0D8)
        case .rare: Color(hex: 0x6FB8FF)
        case .epic: Color(hex: 0xC59BFF)
        case .legendary: Color(hex: 0xF2B84B)
        }
    }

    /// 邊框與徽章用的金屬漸層
    var gradientColors: [Color] {
        switch self {
        case .common: [Color(hex: 0xE4E8F4), Color(hex: 0x9AA3BF), Color(hex: 0xD4D9E8)]
        case .rare: [Color(hex: 0xA9DAFF), Color(hex: 0x4D96F0), Color(hex: 0x8CC8FF)]
        case .epic: [Color(hex: 0xE6CCFF), Color(hex: 0x9C6BF0), Color(hex: 0xD3B0FF)]
        case .legendary: [Color(hex: 0xFFF1B8), Color(hex: 0xF2B84B), Color(hex: 0xC9801E), Color(hex: 0xFFE08A)]
        }
    }

    /// 能力值倍率
    var statMultiplier: Double {
        switch self {
        case .common: 1.0
        case .rare: 1.1
        case .epic: 1.25
        case .legendary: 1.4
        }
    }

    private var order: Int { Rarity.allCases.firstIndex(of: self) ?? 0 }
    static func < (lhs: Rarity, rhs: Rarity) -> Bool { lhs.order < rhs.order }
}

// MARK: - 技能

struct Skill: Codable, Hashable, Sendable {
    var name: String
    var effect: String
    var element: Element?   // nil 代表無屬性（材質系招式）
    var power: Int
    var isHealing: Bool
}

// MARK: - 天氣

enum WeatherKind: String, Codable, CaseIterable, Sendable {
    case clear, cloudy, fog, rain, snow, thunderstorm

    var displayName: LocalizedStringResource {
        switch self {
        case .clear: "晴"
        case .cloudy: "多雲"
        case .fog: "霧"
        case .rain: "雨"
        case .snow: "雪"
        case .thunderstorm: "雷雨"
        }
    }

    var symbol: String {
        switch self {
        case .clear: "sun.max.fill"
        case .cloudy: "cloud.fill"
        case .fog: "cloud.fog.fill"
        case .rain: "cloud.rain.fill"
        case .snow: "cloud.snow.fill"
        case .thunderstorm: "cloud.bolt.rain.fill"
        }
    }

    var isRaining: Bool { self == .rain || self == .thunderstorm }

    /// Open-Meteo 的 WMO 天氣代碼
    init(wmoCode: Int) {
        switch wmoCode {
        case 0, 1: self = .clear
        case 2, 3: self = .cloudy
        case 45, 48: self = .fog
        case 51...67, 80...82: self = .rain
        case 71...77, 85, 86: self = .snow
        case 95...99: self = .thunderstorm
        default: self = .cloudy
        }
    }
}
