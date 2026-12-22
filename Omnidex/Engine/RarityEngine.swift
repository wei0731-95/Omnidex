import Foundation

/// 稀有度 = 物品基礎值 (0–50) + 情境加成 (0–25) + 隨機骰 (0–20) + AI 鑑定 (−5…+5)
enum RarityEngine {

    /// 特別指定的物品基礎值；其餘依材質給預設值。數值是初版，試玩後再調。
    static let baseScores: [String: Int] = [
        "toothbrush": 5, "pen": 6, "paper": 5, "bottle": 6, "cup": 8, "mug": 8,
        "shoe": 10, "slipper": 12, "sandal": 12, "scissors": 14, "book": 14,
        "headphones": 22, "camera": 28, "guitar": 30, "violin": 34,
        "telescope": 45, "trophy": 40, "globe": 32, "crystal": 38,
    ]

    static func baseScore(for label: String, material: Material) -> Int {
        if let score = baseScores[label.lowercased()] { return score }
        switch material {
        case .electronic: return 20
        case .glassCeramic, .metal: return 15
        case .plant: return 14
        case .fabric, .paperWood: return 12
        case .food: return 10
        case .plastic: return 8
        }
    }

    /// 情境加成，最多 25 分。
    static func contextBonus(_ context: CaptureContext) -> Int {
        min(bonusItems(context).reduce(0) { $0 + $1.points }, 25)
    }

    struct BonusItem: Equatable, Sendable {
        enum Kind: Sendable { case night, rain, newPlace, firstOfLabel }
        var kind: Kind
        var points: Int
    }

    static func bonusItems(_ context: CaptureContext) -> [BonusItem] {
        var items: [BonusItem] = []
        if context.isFirstOfLabel { items.append(.init(kind: .firstOfLabel, points: 5)) }
        if context.isNight { items.append(.init(kind: .night, points: 8)) }
        if context.isRaining == true { items.append(.init(kind: .rain, points: 6)) }
        if context.isNewPlace { items.append(.init(kind: .newPlace, points: 6)) }
        return items
    }

    /// 尚未加上 AI 鑑定前的分數；AI 會參考這個分數對應的稀有度寫描述。
    static func preliminaryScore<G: RandomNumberGenerator>(
        label: String,
        material: Material,
        context: CaptureContext,
        using rng: inout G
    ) -> Int {
        baseScore(for: label, material: material)
            + contextBonus(context)
            + Int.random(in: 0...20, using: &rng)
    }

    struct Result: Equatable, Sendable {
        var score: Int
        var rarity: Rarity
        var isShiny: Bool
    }

    /// 加上 AI 鑑定（強制限制在 −5…+5）並決定閃光（1%）。
    static func finalize<G: RandomNumberGenerator>(
        preliminary: Int,
        aiBonus: Int,
        using rng: inout G
    ) -> Result {
        let score = max(0, min(100, preliminary + max(-5, min(5, aiBonus))))
        let shiny = Int.random(in: 0..<100, using: &rng) == 0
        return Result(score: score, rarity: Rarity(score: score), isShiny: shiny)
    }
}

/// 能力值 = 50 × 材質傾向 × 稀有度倍率 ± 5，限制在 10…120。
enum StatEngine {
    static func stats<G: RandomNumberGenerator>(
        material: Material,
        rarity: Rarity,
        using rng: inout G
    ) -> MonsterStats {
        let bias = material.statBias
        func value(_ factor: Double) -> Int {
            let raw = 50 * factor * rarity.statMultiplier + Double(Int.random(in: -5...5, using: &rng))
            return max(10, min(120, Int(raw.rounded())))
        }
        return MonsterStats(
            hp: value(bias.hp),
            attack: value(bias.attack),
            defense: value(bias.defense),
            speed: value(bias.speed)
        )
    }
}

/// 可重現的亂數產生器（SplitMix64）。對戰重播與單元測試用。
struct SeededGenerator: RandomNumberGenerator, Sendable {
    private var state: UInt64
    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// 穩定的字串雜湊（FNV-1a），每次啟動結果都一樣；用在每日任務與 NPC 種子。
enum StableHash {
    static func of(_ string: String) -> UInt64 {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in string.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x0000_0100_0000_01B3
        }
        return hash
    }
}
