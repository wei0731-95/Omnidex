import Testing
import Foundation
@testable import Omnidex

private func combatant(_ id: String, element: Element, material: Material = .plastic, stats: MonsterStats = .init(hp: 60, attack: 60, defense: 60, speed: 60), level: Int = 10) -> Combatant {
    Combatant(
        id: id, name: id, species: id, element: element, material: material, rarity: .rare, isShiny: false,
        level: level, stats: stats,
        skills: [
            Skill(name: "A", effect: "", element: element, power: 60, isHealing: false),
            Skill(name: "B", effect: "", element: nil, power: 45, isHealing: false),
            Skill(name: "C", effect: "", element: nil, power: 0, isHealing: true),
        ]
    )
}

struct BattleEngineTests {
    @Test func sameSeedSameResult() {
        let team = [combatant("a", element: .fire), combatant("b", element: .water), combatant("c", element: .wind)]
        let foes = [combatant("x", element: .thunder), combatant("y", element: .dark), combatant("z", element: .light)]
        var first = BattleEngine(player: team, opponent: foes, seed: 99)
        var second = BattleEngine(player: team, opponent: foes, seed: 99)
        first.autoPlay()
        second.autoPlay()
        #expect(first.winner != nil)
        #expect(first.winner == second.winner)
        #expect(first.turn == second.turn)
    }

    @Test func superEffectiveHitsHarder() {
        let attacker = combatant("a", element: .fire)
        let weak = combatant("w", element: .wind)
        let resist = combatant("r", element: .water)
        let skill = attacker.skills[0]
        #expect(BattleEngine.expectedDamage(skill: skill, attacker: attacker, defender: weak)
                > BattleEngine.expectedDamage(skill: skill, attacker: attacker, defender: resist))
    }

    @Test func materialWeaknessStacks() {
        let attacker = combatant("a", element: .fire)
        let fabric = combatant("f", element: .light, material: .fabric)   // 布怕火
        let metal = combatant("m", element: .light, material: .metal)
        let matchupFabric = BattleEngine.matchup(skill: attacker.skills[0], defender: fabric)
        let matchupMetal = BattleEngine.matchup(skill: attacker.skills[0], defender: metal)
        #expect(matchupFabric.weakness)
        #expect(!matchupMetal.weakness)
        #expect(matchupFabric.total == 1.25)
    }

    @Test func strongerTeamUsuallyWins() {
        let strong = MonsterStats(hp: 120, attack: 120, defense: 110, speed: 100)
        let weak = MonsterStats(hp: 40, attack: 35, defense: 30, speed: 30)
        var wins = 0
        for seed in 1...20 {
            var engine = BattleEngine(
                player: [combatant("a", element: .fire, stats: strong, level: 20)],
                opponent: [combatant("x", element: .fire, stats: weak, level: 5)],
                seed: UInt64(seed)
            )
            engine.autoPlay()
            if engine.winner == .player { wins += 1 }
        }
        #expect(wins >= 18)
    }
}

struct ProgressionTests {
    @Test func levelUpAddsStats() {
        var level = 1, exp = 0
        var stats = MonsterStats(hp: 50, attack: 50, defense: 50, speed: 50)
        let before = stats.total
        let gained = Progression.addExp(500, level: &level, exp: &exp, stats: &stats, material: .metal)
        #expect(gained > 0)
        #expect(level == 1 + gained)
        #expect(stats.total > before)
        #expect(exp < Progression.expToNext(level: level))
    }

    @Test func evolutionNeedsTwoOthers() {
        #expect(!Progression.canEvolve(stage: 0, sameLabelOthers: 1))
        #expect(Progression.canEvolve(stage: 0, sameLabelOthers: 2))
        #expect(!Progression.canEvolve(stage: Progression.maxEvolutionStage, sameLabelOthers: 5))
    }

    @Test func streakCountsConsecutiveDays() {
        let calendar = Calendar(identifier: .gregorian)
        let today = calendar.date(from: DateComponents(year: 2026, month: 12, day: 16, hour: 12))!
        let dates = [0, 1, 2, 4].map { calendar.date(byAdding: .day, value: -$0, to: today)! }
        #expect(Progression.streak(captureDates: dates, today: today, calendar: calendar) == 3)
        let fromYesterday = [1, 2].map { calendar.date(byAdding: .day, value: -$0, to: today)! }
        #expect(Progression.streak(captureDates: fromYesterday, today: today, calendar: calendar) == 2)
    }

    @Test func trainerLevelGrows() {
        #expect(Progression.trainerLevel(exp: 0) == 1)
        #expect(Progression.trainerLevel(exp: 5000) > Progression.trainerLevel(exp: 500))
    }
}

struct QuestEngineTests {
    @Test func dailyQuestsAreStablePerDay() {
        let a = QuestEngine.dailySpecs(dateKey: "2026-12-16", salt: "u1", hasFriends: true)
        let b = QuestEngine.dailySpecs(dateKey: "2026-12-16", salt: "u1", hasFriends: true)
        #expect(a == b)
        #expect(a.count == 3)
    }

    @Test func captureEventCountsForMatchingQuest() {
        let spec = QuestSpec(kind: .captureElement, element: .fire, material: nil, target: 1, rewardExp: 80)
        let hit = QuestEvent.captured(element: .fire, material: .metal, rarity: .common, isNight: false, isNewPlace: false)
        let miss = QuestEvent.captured(element: .water, material: .metal, rarity: .common, isNight: false, isNewPlace: false)
        #expect(QuestEngine.increment(for: spec, event: hit) == 1)
        #expect(QuestEngine.increment(for: spec, event: miss) == 0)
    }

    @Test func nightQuestNeedsNight() {
        let spec = QuestSpec(kind: .captureNight, element: nil, material: nil, target: 1, rewardExp: 80)
        let day = QuestEvent.captured(element: .fire, material: .metal, rarity: .common, isNight: false, isNewPlace: false)
        let night = QuestEvent.captured(element: .fire, material: .metal, rarity: .common, isNight: true, isNewPlace: false)
        #expect(QuestEngine.increment(for: spec, event: day) == 0)
        #expect(QuestEngine.increment(for: spec, event: night) == 1)
    }
}

struct GameContentTests {
    @Test func demoSpeciesHaveThreeSkills() {
        for species in GameContent.demoSpecies {
            #expect(species.skills.count == 3)
        }
    }

    @Test func npcTeamsAreFull() {
        for npc in GameContent.npcTrainers {
            #expect(npc.team.count == 3)
        }
    }
}
