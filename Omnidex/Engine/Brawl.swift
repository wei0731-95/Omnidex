import Foundation

/// 背包內鬥：自己的物靈互相切磋。雙方都交給 AI 出招，玩家在場邊觀戰、猜勝負。
/// 紅角是引擎的 `.player`（畫面左下），藍角是 `.opponent`（畫面右上）。
enum Brawl {
    /// 每天前幾場內鬥有經驗值；之後照樣能打，只是不給經驗（不讓內鬥取代正式對戰）
    static let dailyRewardedMatches = 10
    /// 每天從內鬥（猜勝負、押冠軍）拿到的糖果上限
    static let dailyCandyCap = 5
    static let winnerExp = 30
    static let loserExp = 12
    static let trainerExp = 10
    static let championExp = 60
    /// 觀戰最多打幾回合（引擎每回合至少 1 點傷害、回復有次數限制，實際上不會打到這麼久）
    static let maxTurns = 200

    // MARK: 勝率

    /// 用固定種子模擬很多場，估計紅方的勝率（0…1）。種子固定，同一組對手每次算出來都一樣。
    static func winRate(red: [Combatant], blue: [Combatant], trials: Int = 160, seed: UInt64) -> Double {
        guard !red.isEmpty, !blue.isEmpty, trials > 0 else { return 0.5 }
        var wins = 0
        for trial in 0..<trials {
            var engine = BattleEngine(player: red, opponent: blue, seed: seed &+ UInt64(trial) &* 0x9E37_79B9_7F4A_7C15)
            engine.autoPlay(maxTurns: maxTurns)
            if decide(engine) == .player { wins += 1 }
        }
        return Double(wins) / Double(trials)
    }

    /// 分出勝負的一方；萬一打到回合上限還沒結束，剩餘體力比例高的贏
    static func decide(_ engine: BattleEngine) -> BattleSide {
        if let winner = engine.winner { return winner }
        let red = engine.player.reduce(0) { $0 + $1.hpFraction }
        let blue = engine.opponent.reduce(0) { $0 + $1.hpFraction }
        return red >= blue ? .player : .opponent
    }

    // MARK: 猜勝負

    enum Odds: Equatable, Sendable { case favorite, even, underdog }

    static func odds(forWinRate rate: Double) -> Odds {
        if rate >= 0.65 { return .favorite }
        if rate < 0.35 { return .underdog }
        return .even
    }

    /// 猜中可以拿幾顆糖果：押冷門拿比較多，押大熱門沒有糖果（不然每天挑強打弱就能刷糖果）
    static func candies(forPickWinRate rate: Double) -> Int {
        switch odds(forWinRate: rate) {
        case .favorite: 0
        case .even: 1
        case .underdog: 2
        }
    }

    /// 淘汰賽押中冠軍的糖果
    static func championCandies(entrants: Int) -> Int { entrants >= 8 ? 3 : 2 }
}

/// 一隻物靈的內鬥戰績（存在訓練家資料裡，不跟著物靈上雲端）
struct BrawlRecord: Codable, Equatable, Sendable {
    var wins = 0
    var losses = 0
    /// 淘汰賽冠軍次數
    var titles = 0

    var matches: Int { wins + losses }
}

// MARK: - 淘汰賽

/// 單淘汰賽程。參賽數必須是 2 的次方（App 用 4 或 8）。
struct BrawlBracket: Equatable, Sendable {
    struct Match: Equatable, Sendable, Identifiable {
        var round: Int
        var index: Int
        var red: String?
        var blue: String?
        var winner: String?

        var id: String { "\(round)-\(index)" }
        var isReady: Bool { red != nil && blue != nil && winner == nil }
        var loser: String? {
            guard let winner else { return nil }
            return winner == red ? blue : red
        }
    }

    let entrants: [String]
    private(set) var rounds: [[Match]]

    static func isValidSize(_ count: Int) -> Bool { count >= 2 && count.nonzeroBitCount == 1 }

    init(entrants: [String]) {
        precondition(Self.isValidSize(entrants.count), "參賽數必須是 2 的次方")
        self.entrants = entrants
        var rounds: [[Match]] = []
        var count = entrants.count / 2
        while count >= 1 {
            let round = rounds.count
            rounds.append((0..<count).map { Match(round: round, index: $0) })
            count /= 2
        }
        for index in rounds[0].indices {
            rounds[0][index].red = entrants[index * 2]
            rounds[0][index].blue = entrants[index * 2 + 1]
        }
        self.rounds = rounds
    }

    /// 下一場要打的比賽（依輪次、場次順序）
    var nextMatch: Match? { rounds.joined().first { $0.isReady } }
    var champion: String? { rounds.last?.first?.winner }
    var isFinished: Bool { champion != nil }
    var hasStarted: Bool { rounds.joined().contains { $0.winner != nil } }
    var playedCount: Int { rounds.joined().filter { $0.winner != nil }.count }
    var totalMatches: Int { entrants.count - 1 }

    /// 記下勝者，並把勝者送進下一輪對應的位置。勝者不是這場的參賽者就忽略。
    mutating func record(winner: String, round: Int, index: Int) {
        guard rounds.indices.contains(round), rounds[round].indices.contains(index) else { return }
        let match = rounds[round][index]
        guard match.isReady, winner == match.red || winner == match.blue else { return }
        rounds[round][index].winner = winner
        let next = round + 1
        guard rounds.indices.contains(next) else { return }
        if index.isMultiple(of: 2) {
            rounds[next][index / 2].red = winner
        } else {
            rounds[next][index / 2].blue = winner
        }
    }

    func isEliminated(_ id: String) -> Bool {
        rounds.joined().contains { $0.loser == id }
    }

    /// 輪次名稱：最後一輪是決賽，倒數第二輪準決賽，再往前是八強賽
    func roundName(_ round: Int) -> LocalizedStringResource {
        switch rounds.count - 1 - round {
        case 0: "決賽"
        case 1: "準決賽"
        case 2: "八強賽"
        default: "第 \(round + 1) 輪"
        }
    }
}
