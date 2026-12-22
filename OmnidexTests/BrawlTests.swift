import Testing
import Foundation
@testable import Omnidex

private func fighter(_ id: String, element: Element = .fire, power: Int = 60, level: Int = 10) -> Combatant {
    Combatant(
        id: id, name: id, species: id, element: element, material: .plastic, rarity: .rare, isShiny: false,
        level: level, stats: .init(hp: power, attack: power, defense: power, speed: power),
        skills: [
            Skill(name: "A", effect: "", element: element, power: 60, isHealing: false),
            Skill(name: "B", effect: "", element: nil, power: 45, isHealing: false),
            Skill(name: "C", effect: "", element: nil, power: 0, isHealing: true),
        ]
    )
}

struct BrawlOddsTests {
    @Test func sameSeedSameWinRate() {
        let red = [fighter("r")]
        let blue = [fighter("b", element: .water)]
        #expect(Brawl.winRate(red: red, blue: blue, seed: 7) == Brawl.winRate(red: red, blue: blue, seed: 7))
    }

    @Test func muchStrongerSideIsFavorite() {
        let strong = [fighter("strong", power: 130, level: 30)]
        let weak = [fighter("weak", power: 40, level: 3)]
        let rate = Brawl.winRate(red: strong, blue: weak, seed: 1)
        #expect(rate > 0.9)
        #expect(Brawl.odds(forWinRate: rate) == .favorite)
        #expect(Brawl.odds(forWinRate: 1 - rate) == .underdog)
    }

    @Test func mirrorMatchIsCloseToEven() {
        let rate = Brawl.winRate(red: [fighter("a")], blue: [fighter("b")], trials: 400, seed: 3)
        #expect(rate > 0.3 && rate < 0.7)
    }

    @Test func underdogPaysMoreThanFavorite() {
        #expect(Brawl.candies(forPickWinRate: 0.9) == 0)
        #expect(Brawl.candies(forPickWinRate: 0.5) == 1)
        #expect(Brawl.candies(forPickWinRate: 0.2) == 2)
        #expect(Brawl.championCandies(entrants: 8) > Brawl.championCandies(entrants: 4))
    }

    @Test func autoTurnsAlwaysFinish() {
        var engine = BattleEngine(player: [fighter("r")], opponent: [fighter("b", element: .water)], seed: 11)
        while engine.winner == nil && engine.turn < Brawl.maxTurns { _ = engine.playAutoTurn() }
        #expect(engine.winner != nil)
        #expect(Brawl.decide(engine) == engine.winner)
    }
}

struct BrawlBracketTests {
    @Test func eightEntrantsMakeThreeRounds() {
        let bracket = BrawlBracket(entrants: (1...8).map { "m\($0)" })
        #expect(bracket.rounds.map(\.count) == [4, 2, 1])
        #expect(bracket.totalMatches == 7)
        #expect(bracket.nextMatch?.red == "m1")
        #expect(bracket.nextMatch?.blue == "m2")
        #expect(!bracket.hasStarted)
    }

    @Test func winnersAdvanceToTheRightSlot() {
        var bracket = BrawlBracket(entrants: ["a", "b", "c", "d"])
        bracket.record(winner: "b", round: 0, index: 0)
        bracket.record(winner: "c", round: 0, index: 1)
        #expect(bracket.rounds[1][0].red == "b")
        #expect(bracket.rounds[1][0].blue == "c")
        #expect(bracket.isEliminated("a"))
        #expect(!bracket.isEliminated("b"))
        bracket.record(winner: "c", round: 1, index: 0)
        #expect(bracket.champion == "c")
        #expect(bracket.isFinished)
        #expect(bracket.nextMatch == nil)
        #expect(bracket.playedCount == 3)
    }

    @Test func ignoresWinnerWhoIsNotInTheMatch() {
        var bracket = BrawlBracket(entrants: ["a", "b", "c", "d"])
        bracket.record(winner: "c", round: 0, index: 0)
        #expect(bracket.rounds[0][0].winner == nil)
        // 下一輪還沒湊齊兩位，不能先打
        bracket.record(winner: "a", round: 1, index: 0)
        #expect(bracket.rounds[1][0].winner == nil)
    }

    @Test func onlyPowersOfTwoAreValid() {
        #expect(BrawlBracket.isValidSize(4))
        #expect(BrawlBracket.isValidSize(8))
        #expect(!BrawlBracket.isValidSize(6))
        #expect(!BrawlBracket.isValidSize(1))
    }
}

struct BrawlRecordTests {
    @Test func oldTrainerSaveDecodesWithEmptyBrawlData() throws {
        let json = #"{"name":"小明","exp":120,"wins":3,"losses":1}"#
        let trainer = try JSONDecoder().decode(TrainerData.self, from: Data(json.utf8))
        #expect(trainer.brawlRecords.isEmpty)
        #expect(trainer.brawlMatchesToday == 0)
        #expect(trainer.brawlCorrectPicks == 0)
    }

    @Test func brawlRecordRoundTrips() throws {
        var trainer = TrainerData()
        trainer.brawlRecords["x"] = BrawlRecord(wins: 3, losses: 1, titles: 1)
        trainer.brawlTournaments = 2
        let decoded = try JSONDecoder().decode(TrainerData.self, from: JSONEncoder().encode(trainer))
        #expect(decoded.brawlRecords["x"]?.wins == 3)
        #expect(decoded.brawlRecords["x"]?.matches == 4)
        #expect(decoded.brawlTournaments == 2)
    }
}
