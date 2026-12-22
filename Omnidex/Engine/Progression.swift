import Foundation

/// 等級、經驗值、進化、連續捕捉天數。全部是純函式。
enum Progression {

    // MARK: 物靈等級

    static let maxLevel = 50
    static let statCap = 200

    /// 從 `level` 升到下一級需要的經驗值
    static func expToNext(level: Int) -> Int { 60 + level * 30 }

    /// 加經驗值；回傳升了幾級。升級時依材質傾向成長能力值。
    @discardableResult
    static func addExp(_ amount: Int, level: inout Int, exp: inout Int, stats: inout MonsterStats, material: Material) -> Int {
        guard amount > 0, level < maxLevel else { return 0 }
        exp += amount
        var gained = 0
        while level < maxLevel, exp >= expToNext(level: level) {
            exp -= expToNext(level: level)
            level += 1
            gained += 1
            stats = grow(stats, material: material, levels: 1)
        }
        if level >= maxLevel { exp = 0 }
        return gained
    }

    /// 每升一級，能力值依材質傾向成長約 2 點
    static func grow(_ stats: MonsterStats, material: Material, levels: Int) -> MonsterStats {
        guard levels > 0 else { return stats }
        let bias = material.statBias
        func add(_ value: Int, _ factor: Double) -> Int {
            min(statCap, value + Int((2.0 * factor * Double(levels)).rounded()))
        }
        return MonsterStats(
            hp: add(stats.hp, bias.hp),
            attack: add(stats.attack, bias.attack),
            defense: add(stats.defense, bias.defense),
            speed: add(stats.speed, bias.speed)
        )
    }

    /// 戰力（顯示用）
    static func power(stats: MonsterStats, level: Int) -> Int {
        Int((Double(stats.total) * (1 + 0.04 * Double(level - 1))).rounded())
    }

    // MARK: 訓練家等級

    static func trainerLevel(exp: Int) -> Int {
        1 + Int((Double(max(0, exp)) / 60).squareRoot())
    }

    /// 目前等級內的進度（0…1）
    static func trainerProgress(exp: Int) -> Double {
        let level = trainerLevel(exp: exp)
        let start = Double((level - 1) * (level - 1) * 60)
        let end = Double(level * level * 60)
        return min(1, max(0, (Double(exp) - start) / (end - start)))
    }

    // MARK: 進化

    static let maxEvolutionStage = 2
    static let evolutionCost = 2

    struct EvolutionCandidate: Sendable {
        var monsterID: String
        var label: String
        var stage: Int
    }

    /// 可以被 `main` 吸收的同類物靈（不含自己），等級低的優先被吸收
    static func absorbable<T>(for mainID: String, label: String, in all: [T], id: (T) -> String, labelOf: (T) -> String, level: (T) -> Int) -> [T] {
        all.filter { id($0) != mainID && labelOf($0) == label }
            .sorted { level($0) < level($1) }
    }

    static func canEvolve(stage: Int, sameLabelOthers: Int) -> Bool {
        stage < maxEvolutionStage && sameLabelOthers >= evolutionCost
    }

    /// 進化後的能力值：×1.15 再 +8
    static func evolvedStats(_ stats: MonsterStats) -> MonsterStats {
        func up(_ v: Int) -> Int { min(statCap, Int((Double(v) * 1.15).rounded()) + 8) }
        return MonsterStats(hp: up(stats.hp), attack: up(stats.attack), defense: up(stats.defense), speed: up(stats.speed))
    }

    /// 進化後的稀有度分數 +12（可能升階）
    static func evolvedScore(_ score: Int) -> Int { min(100, score + 12) }

    // MARK: 連續捕捉天數

    static func dateKey(_ date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// 從今天（或昨天）往回數，連續有捕捉紀錄的天數
    static func streak(captureDates: [Date], today: Date = .now, calendar: Calendar = .current) -> Int {
        let keys = Set(captureDates.map { dateKey($0, calendar: calendar) })
        var day = calendar.startOfDay(for: today)
        if !keys.contains(dateKey(day, calendar: calendar)) {
            guard let yesterday = calendar.date(byAdding: .day, value: -1, to: day),
                  keys.contains(dateKey(yesterday, calendar: calendar)) else { return 0 }
            day = yesterday
        }
        var count = 0
        while keys.contains(dateKey(day, calendar: calendar)) {
            count += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: day) else { break }
            day = previous
        }
        return count
    }
}
