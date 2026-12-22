import Foundation

/// 成就判定用的統計數字。大多從目前資料算出來，重裝 App 從雲端還原後也會自動重新解鎖。
struct AchievementStats: Sendable, Equatable {
    var captured = 0
    var collected = 0
    var elements = 0
    var materials = 0
    var gridCells = 0
    var epicOrAbove = 0
    var legendary = 0
    var shiny = 0
    var maxLevel = 0
    var maxStage = 0
    var evolutions = 0
    var wins = 0
    var doctorWins = 0
    var towerBest = 0
    var captureStreak = 0
    var checkInStreak = 0
    var checkInTotal = 0
    var nightCaptures = 0
    var places = 0
    var weathers = 0
    var friends = 0
    var giftsSent = 0
    var brawlCorrectPicks = 0
    var brawlTournaments = 0
}

enum AchievementTier: Int, Codable, Sendable, Comparable {
    case bronze, silver, gold

    var rewardExp: Int {
        switch self {
        case .bronze: 40
        case .silver: 100
        case .gold: 250
        }
    }

    var rewardCandies: Int {
        switch self {
        case .bronze: 0
        case .silver: 1
        case .gold: 3
        }
    }

    static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
}

enum Achievement: String, CaseIterable, Identifiable, Sendable {
    // 收集
    case firstCapture, collect10, collect30, collect60
    case allElements, allMaterials, grid12, grid24, grid48
    case epic, legendary, shiny
    // 成長
    case firstEvolution, finalForm, level20, level40
    // 對戰
    case firstWin, wins20, wins100, beatDoctor, tower5, tower15, tower30
    case brawlCup, brawlSeer
    // 探險與日常
    case streak7, checkIn7, checkIn30, nightOwl, places5, weathers4
    // 社交
    case friends3, firstGift

    var id: String { rawValue }

    enum Category: CaseIterable, Identifiable {
        case collection, growth, battle, adventure, social
        var id: Self { self }

        var title: LocalizedStringResource {
            switch self {
            case .collection: "收集"
            case .growth: "成長"
            case .battle: "對戰"
            case .adventure: "探險與日常"
            case .social: "社交"
            }
        }
    }

    var category: Category {
        switch self {
        case .firstCapture, .collect10, .collect30, .collect60, .allElements, .allMaterials,
             .grid12, .grid24, .grid48, .epic, .legendary, .shiny: .collection
        case .firstEvolution, .finalForm, .level20, .level40: .growth
        case .firstWin, .wins20, .wins100, .beatDoctor, .tower5, .tower15, .tower30, .brawlCup, .brawlSeer: .battle
        case .streak7, .checkIn7, .checkIn30, .nightOwl, .places5, .weathers4: .adventure
        case .friends3, .firstGift: .social
        }
    }

    var tier: AchievementTier {
        switch self {
        case .firstCapture, .collect10, .grid12, .firstEvolution, .level20, .firstWin, .tower5,
             .checkIn7, .nightOwl, .friends3, .firstGift, .brawlCup: .bronze
        case .collect30, .allElements, .allMaterials, .grid24, .epic, .finalForm, .level40, .wins20,
             .tower15, .streak7, .places5, .weathers4, .brawlSeer: .silver
        case .collect60, .grid48, .legendary, .shiny, .wins100, .beatDoctor, .tower30, .checkIn30: .gold
        }
    }

    var symbol: String {
        switch self {
        case .firstCapture: "camera.fill"
        case .collect10: "books.vertical.fill"
        case .collect30: "book.fill"
        case .collect60: "building.columns.fill"
        case .allElements: "circle.hexagongrid.fill"
        case .allMaterials: "cube.fill"
        case .grid12: "square.grid.3x3.topleft.filled"
        case .grid24: "square.grid.3x3.middle.filled"
        case .grid48: "square.grid.3x3.fill"
        case .epic: "diamond.fill"
        case .legendary: "crown.fill"
        case .shiny: "sparkles"
        case .firstEvolution: "arrow.up.forward.circle.fill"
        case .finalForm: "star.circle.fill"
        case .level20: "leaf.fill"
        case .level40: "tree.fill"
        case .firstWin: "bolt.fill"
        case .wins20: "flag.checkered"
        case .wins100: "trophy.fill"
        case .beatDoctor: "graduationcap.fill"
        case .tower5: "building.fill"
        case .tower15: "building.2.fill"
        case .tower30: "mountain.2.fill"
        case .brawlCup: "backpack.fill"
        case .brawlSeer: "eye.fill"
        case .streak7: "flame.fill"
        case .checkIn7: "calendar.badge.checkmark"
        case .checkIn30: "calendar"
        case .nightOwl: "moon.stars.fill"
        case .places5: "map.fill"
        case .weathers4: "cloud.sun.rain.fill"
        case .friends3: "person.3.fill"
        case .firstGift: "gift.fill"
        }
    }

    var title: LocalizedStringResource {
        switch self {
        case .firstCapture: "初次邂逅"
        case .collect10: "小小收藏家"
        case .collect30: "圖鑑學者"
        case .collect60: "萬物博物館"
        case .allElements: "六元素齊聚"
        case .allMaterials: "材質鑑定師"
        case .grid12: "點亮星圖"
        case .grid24: "半張星圖"
        case .grid48: "完整星圖"
        case .epic: "史詩發現"
        case .legendary: "傳說降臨"
        case .shiny: "閃閃發光"
        case .firstEvolution: "蛻變"
        case .finalForm: "極致型態"
        case .level20: "茁壯成長"
        case .level40: "身經百戰"
        case .firstWin: "初勝"
        case .wins20: "常勝訓練家"
        case .wins100: "百戰百勝"
        case .beatDoctor: "超越博士"
        case .tower5: "登塔新手"
        case .tower15: "高塔攀登者"
        case .tower30: "登峰造極"
        case .brawlCup: "背包盃"
        case .brawlSeer: "慧眼識英雄"
        case .streak7: "七日探險"
        case .checkIn7: "風雨無阻"
        case .checkIn30: "忠實訓練家"
        case .nightOwl: "夜行者"
        case .places5: "旅行家"
        case .weathers4: "氣象觀察員"
        case .friends3: "好友圈"
        case .firstGift: "分享喜悅"
        }
    }

    var detail: LocalizedStringResource {
        switch self {
        case .firstCapture: "捕捉第一隻物靈"
        case .collect10: "圖鑑裡有 10 隻物靈"
        case .collect30: "圖鑑裡有 30 隻物靈"
        case .collect60: "圖鑑裡有 60 隻物靈"
        case .allElements: "收集全部 6 種屬性"
        case .allMaterials: "收集全部 8 種材質"
        case .grid12: "收集格點亮 12 格"
        case .grid24: "收集格點亮 24 格"
        case .grid48: "收集格全部 48 格點亮"
        case .epic: "擁有一隻史詩以上的物靈"
        case .legendary: "擁有一隻傳說物靈"
        case .shiny: "擁有一隻閃光物靈"
        case .firstEvolution: "讓物靈進化一次"
        case .finalForm: "讓物靈進化到第三型態"
        case .level20: "有物靈達到 Lv 20"
        case .level40: "有物靈達到 Lv 40"
        case .firstWin: "贏得第一場對戰"
        case .wins20: "累積 20 場勝利"
        case .wins100: "累積 100 場勝利"
        case .beatDoctor: "在訓練場擊敗萬物博士"
        case .tower5: "通過挑戰塔第 5 層"
        case .tower15: "通過挑戰塔第 15 層"
        case .tower30: "通過挑戰塔第 30 層"
        case .brawlCup: "辦完一場背包內鬥淘汰賽"
        case .brawlSeer: "內鬥猜中勝負 10 次"
        case .streak7: "連續 7 天都有捕捉"
        case .checkIn7: "連續簽到 7 天"
        case .checkIn30: "累積簽到 30 天"
        case .nightOwl: "在深夜（22 點到 5 點）捕捉物靈"
        case .places5: "在 5 個不同地點捕捉"
        case .weathers4: "在 4 種不同天氣捕捉"
        case .friends3: "擁有 3 位好友"
        case .firstGift: "送出第一份禮物"
        }
    }

    var target: Int {
        switch self {
        case .firstCapture, .epic, .legendary, .shiny, .firstEvolution, .firstWin, .beatDoctor, .nightOwl, .firstGift, .brawlCup: 1
        case .brawlSeer: 10
        case .collect10: 10
        case .collect30: 30
        case .collect60: 60
        case .allElements: Element.allCases.count
        case .allMaterials: Material.allCases.count
        case .grid12: 12
        case .grid24: 24
        case .grid48: Element.allCases.count * Material.allCases.count
        case .finalForm: Progression.maxEvolutionStage
        case .level20: 20
        case .level40: 40
        case .wins20: 20
        case .wins100: 100
        case .tower5: 5
        case .tower15: 15
        case .tower30: 30
        case .streak7, .checkIn7: 7
        case .checkIn30: 30
        case .places5: 5
        case .weathers4: 4
        case .friends3: 3
        }
    }

    /// 目前進度（可能超過 target）
    func value(in s: AchievementStats) -> Int {
        switch self {
        case .firstCapture: s.captured
        case .collect10, .collect30, .collect60: s.collected
        case .allElements: s.elements
        case .allMaterials: s.materials
        case .grid12, .grid24, .grid48: s.gridCells
        case .epic: s.epicOrAbove
        case .legendary: s.legendary
        case .shiny: s.shiny
        case .firstEvolution: s.evolutions
        case .finalForm: s.maxStage
        case .level20, .level40: s.maxLevel
        case .firstWin, .wins20, .wins100: s.wins
        case .beatDoctor: s.doctorWins
        case .tower5, .tower15, .tower30: s.towerBest
        case .brawlCup: s.brawlTournaments
        case .brawlSeer: s.brawlCorrectPicks
        case .streak7: s.captureStreak
        case .checkIn7: s.checkInStreak
        case .checkIn30: s.checkInTotal
        case .nightOwl: s.nightCaptures
        case .places5: s.places
        case .weathers4: s.weathers
        case .friends3: s.friends
        case .firstGift: s.giftsSent
        }
    }

    func isMet(by stats: AchievementStats) -> Bool { value(in: stats) >= target }

    func progress(in stats: AchievementStats) -> Double {
        min(1, Double(value(in: stats)) / Double(max(1, target)))
    }

    /// 這次新達成、之前還沒解鎖的成就
    static func newlyUnlocked(stats: AchievementStats, unlocked: Set<String>) -> [Achievement] {
        allCases.filter { !unlocked.contains($0.rawValue) && $0.isMet(by: stats) }
    }
}
