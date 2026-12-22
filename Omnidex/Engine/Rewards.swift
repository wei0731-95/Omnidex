import Foundation

// MARK: - 每日簽到

/// 7 天一輪的簽到獎勵。中斷一天就從第 1 天重新開始。全部是純函式。
enum CheckIn {
    static let cycle = 7

    struct Reward: Equatable, Sendable {
        var exp: Int
        var candies: Int
        var isBig: Bool { candies >= 3 }
    }

    /// 第 `day` 天（1…7）的獎勵
    static func reward(day: Int) -> Reward {
        switch day {
        case 1: Reward(exp: 30, candies: 1)
        case 2: Reward(exp: 40, candies: 0)
        case 3: Reward(exp: 50, candies: 1)
        case 4: Reward(exp: 60, candies: 0)
        case 5: Reward(exp: 70, candies: 2)
        case 6: Reward(exp: 80, candies: 0)
        default: Reward(exp: 200, candies: 5)
        }
    }

    struct Status: Equatable, Sendable {
        /// 今天還沒簽
        var canClaim: Bool
        /// 簽完今天後的連續天數
        var streakAfterClaim: Int
        /// 這一輪已經簽了幾天（0…7），畫面上打勾用
        var claimedInCycle: Int
        /// 今天是這輪的第幾天（1…7）
        var todayInCycle: Int
    }

    static func status(lastKey: String?, streak: Int, today: Date = .now, calendar: Calendar = .current) -> Status {
        let todayKey = Progression.dateKey(today, calendar: calendar)
        let yesterday = calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: today)) ?? today
        let yesterdayKey = Progression.dateKey(yesterday, calendar: calendar)

        if lastKey == todayKey {
            let inCycle = streak <= 0 ? 0 : (streak - 1) % cycle + 1
            return Status(canClaim: false, streakAfterClaim: streak, claimedInCycle: inCycle, todayInCycle: max(1, inCycle))
        }
        let next = lastKey == yesterdayKey ? streak + 1 : 1
        let day = (next - 1) % cycle + 1
        return Status(canClaim: true, streakAfterClaim: next, claimedInCycle: day - 1, todayInCycle: day)
    }
}

// MARK: - 經驗糖果

enum ExpCandy {
    /// 一顆糖果給的物靈經驗值
    static let exp = 120
}

// MARK: - 挑戰塔

/// 一層比一層強的 NPC 關卡，每 5 層一隻守關者。隊伍由樓層決定（固定種子），每個人遇到的都一樣。
enum Tower {
    static let maxFloor = 50

    static func isBoss(_ floor: Int) -> Bool { floor % 5 == 0 }

    /// 該層對手的等級
    static func level(for floor: Int) -> Int {
        min(Progression.maxLevel, 2 + Int((Double(floor) * 1.2).rounded()))
    }

    struct Reward: Equatable, Sendable {
        var exp: Int
        var candies: Int
    }

    /// 前幾層的能力值打折（內建物靈的基礎能力偏高，Lv 2 的史詩物靈也很痛），第 15 層起全額
    static func statScale(_ floor: Int) -> Double {
        min(1, 0.7 + Double(floor) * 0.02)
    }

    /// 一般對手最高可以出現到哪個稀有度
    static func rarityCap(_ floor: Int) -> Rarity {
        switch floor {
        case ..<10: .rare
        case ..<25: .epic
        default: .legendary
        }
    }

    /// 第一次通過該層的獎勵（和一般對戰的經驗值分開算）
    static func reward(floor: Int) -> Reward {
        var candies = isBoss(floor) ? 1 + floor / 15 : 0
        if floor % 10 == 0 { candies += 1 }
        return Reward(exp: 40 + floor * 6, candies: candies)
    }

    /// 從模板裡挑出該層的三隻。守關者那層，帶頭的是高稀有度且等級較高、會閃光的那隻。
    static func team(floor: Int, templates: [SpeciesTemplate]) -> [MonsterSnapshot] {
        guard !templates.isEmpty else { return [] }
        var rng = SeededGenerator(seed: UInt64(floor) &* 0x9E37_79B9_7F4A_7C15 &+ 0xD1B5)
        let level = level(for: floor)
        var picks: [SpeciesTemplate] = []

        if isBoss(floor) {
            let strong = templates.filter { $0.rarity >= .epic }
            if let boss = (strong.isEmpty ? templates : strong).randomElement(using: &rng) {
                picks.append(boss)
            }
        }
        let capped = templates.filter { $0.rarity <= rarityCap(floor) && !picks.map(\.key).contains($0.key) }
        var pool = capped.count >= 3 ? capped : templates.filter { !picks.map(\.key).contains($0.key) }
        while picks.count < 3, !pool.isEmpty {
            let index = Int(rng.next() % UInt64(pool.count))
            picks.append(pool.remove(at: index))
        }

        return picks.enumerated().map { index, template in
            let isLead = isBoss(floor) && index == 0
            let lv = isLead ? min(Progression.maxLevel, level + 3) : max(1, level - (index == 2 ? 1 : 0))
            var snapshot = template.snapshot(id: "tower-\(floor)-\(index)", level: lv)
            let scale = statScale(floor)
            snapshot.hp = max(10, Int(Double(snapshot.hp) * scale))
            snapshot.attack = max(10, Int(Double(snapshot.attack) * scale))
            snapshot.defense = max(10, Int(Double(snapshot.defense) * scale))
            snapshot.speed = max(10, Int(Double(snapshot.speed) * scale))
            if isLead {
                snapshot.isShiny = true
                let boosted = MonsterStats(
                    hp: min(Progression.statCap, Int(Double(snapshot.hp) * 1.2)),
                    attack: min(Progression.statCap, Int(Double(snapshot.attack) * 1.15)),
                    defense: min(Progression.statCap, Int(Double(snapshot.defense) * 1.15)),
                    speed: snapshot.speed
                )
                snapshot.hp = boosted.hp
                snapshot.attack = boosted.attack
                snapshot.defense = boosted.defense
            }
            return snapshot
        }
    }
}
