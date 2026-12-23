import Foundation

/// 好感度：摸摸、餵糖果、一起打贏對戰都會變親近。純規則，方便測試。
enum Bond {
    static let maxLevel = 5
    /// 每一級需要的累積點數（第 1 級從 0 開始）
    static let thresholds = [0, 12, 36, 80, 150]

    static let petPoints = 1
    static let candyPoints = 4
    static let victoryPoints = 3
    /// 摸摸每天最多增加幾次好感（再多也可以摸，只是不加點數）
    static let dailyPets = 10

    static func level(points: Int) -> Int {
        thresholds.lastIndex { points >= $0 }.map { $0 + 1 } ?? 1
    }

    /// 目前這一級的進度（0…1）；滿級是 1
    static func progress(points: Int) -> Double {
        let level = level(points: points)
        guard level < maxLevel else { return 1 }
        let start = thresholds[level - 1], end = thresholds[level]
        return min(1, max(0, Double(points - start) / Double(end - start)))
    }

    /// 第一次升到這一級時送的糖果
    static func reward(level: Int) -> Int {
        switch level {
        case 2: 1
        case 3: 2
        case 4: 3
        case 5: 5
        default: 0
        }
    }

    static func title(level: Int) -> String {
        switch level {
        case 1: String(localized: "剛認識")
        case 2: String(localized: "熟悉")
        case 3: String(localized: "好朋友")
        case 4: String(localized: "摯友")
        default: String(localized: "靈魂夥伴")
        }
    }
}

/// 今日任務全部領完後的寶箱
enum QuestChest {
    static let candies = 3

    enum State: Equatable {
        /// 還有任務沒領
        case locked(claimed: Int, total: Int)
        case ready
        case opened
    }

    static func state(claimed: Int, total: Int, openedKey: String?, today: String) -> State {
        if openedKey == today { return .opened }
        return total > 0 && claimed >= total ? .ready : .locked(claimed: claimed, total: total)
    }
}
