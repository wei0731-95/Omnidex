import Testing
import Foundation
@testable import Omnidex

private func fighter(
    _ id: String, element: Omnidex.Element = .wind, material: Omnidex.Material = .plastic,
    stats: MonsterStats = .init(hp: 60, attack: 60, defense: 60, speed: 60), level: Int = 10, power: Int = 60
) -> Combatant {
    Combatant(
        id: id, name: id, species: id, element: element, material: material, rarity: .rare, isShiny: false,
        level: level, stats: stats,
        skills: [
            Skill(name: "A", effect: "", element: element, power: power, isHealing: false),
            Skill(name: "B", effect: "", element: nil, power: 55, isHealing: false),
            Skill(name: "C", effect: "", element: nil, power: 0, isHealing: true),
        ]
    )
}

/// 打不死的沙包：用來觀察單一招式的效果
private func dummy(_ id: String = "dummy", element: Omnidex.Element = .wind, material: Omnidex.Material = .plastic, speed: Int = 10) -> Combatant {
    fighter(id, element: element, material: material, stats: .init(hp: 2000, attack: 1, defense: 60, speed: speed))
}

private extension Array where Element == BattleStep {
    var events: [BattleEvent] { map(\.event) }
    func hits(on side: BattleSide) -> [(damage: Int, critical: Bool, guarded: Bool)] {
        compactMap {
            if case .hit(let target, let damage, _, _, let critical, let guarded, _, _) = $0.event, target == side { (damage, critical, guarded) } else { nil }
        }
    }
}

struct BattleRulesTests {
    @Test func replayIsIdentical() {
        let team = [fighter("a", element: .fire, material: .paperWood), fighter("b", element: .dark, material: .food)]
        let foes = [fighter("x", element: .thunder, material: .electronic), fighter("y", element: .light, material: .metal)]
        var first = BattleEngine(player: team, opponent: foes, seed: 7)
        var second = BattleEngine(player: team, opponent: foes, seed: 7)
        while first.winner == nil {
            #expect(first.playAutoTurn().events == second.playAutoTurn().events)
        }
        #expect(first.winner == second.winner)
    }

    @Test func recordingDoesNotChangeTheResult() {
        // 勝率模擬不記錄快照，結果要和觀戰時一模一樣
        let red = [fighter("a", element: .fire, material: .plant)], blue = [fighter("x", element: .water, material: .fabric)]
        var watched = BattleEngine(player: red, opponent: blue, seed: 21)
        var simulated = watched
        while watched.winner == nil { watched.playAutoTurn() }
        simulated.autoPlay()
        #expect(watched.winner == simulated.winner)
        #expect(watched.turn == simulated.turn)
        #expect(watched.activePlayer.hp == simulated.activePlayer.hp)
    }

    @Test func oldSkillDataMapsToNewKinds() {
        let me = fighter("a", element: .thunder, material: .glassCeramic)
        #expect(BattleRules.kind(of: me.skills[0], owner: me) == .elemental(.thunder))
        #expect(BattleRules.kind(of: me.skills[1], owner: me) == .technique(.glassCeramic))
        #expect(BattleRules.kind(of: me.skills[2], owner: me) == .recover)
    }

    @Test func burnTicksThreeTimesThenEnds() {
        // 必殺技一定附加異常，拿來測灼傷最穩
        var me = fighter("a", element: .fire)
        me.energy = BattleRules.maxEnergy
        // 對手 AI 會用回復技解除灼傷，這裡只看灼傷本身，所以不給牠回復
        var target = dummy()
        target.healsLeft = 0
        var engine = BattleEngine(player: [me], opponent: [target], seed: 3)
        var ticks = 0
        var ended = false
        for turn in 0..<3 {
            // 第一回合放必殺，之後兩回合只回復，不補上新的灼傷
            for event in engine.playTurn(turn == 0 ? .ultimate : .skill(2)).events {
                if case .selfDamage(.opponent, _, .burn) = event { ticks += 1 }
                if case .statusEnded(.opponent, .burn) = event { ended = true }
            }
        }
        #expect(ticks == 3)
        #expect(ended)
        #expect(!engine.activeOpponent.has(.burn))
    }

    @Test func recoverCleansesStatus() {
        var me = fighter("a")
        me.statuses = [StatusEffect(kind: .burn, turns: 3), StatusEffect(kind: .fear, turns: 3)]
        me.hp = 20
        var engine = BattleEngine(player: [me], opponent: [dummy()], seed: 3)
        let events = engine.playTurn(.skill(2)).events
        #expect(events.contains(.cleansed(side: .player)))
        #expect(!engine.activePlayer.has(.fear))
        #expect(engine.activePlayer.healsLeft == BattleEngine.healLimit - 1)
    }

    @Test func multiHitLandsTwoToFourTimes() {
        var counts = Set<Int>()
        for seed in 1...40 {
            var engine = BattleEngine(player: [fighter("a", material: .paperWood)], opponent: [dummy()], seed: UInt64(seed))
            counts.insert(engine.playTurn(.skill(1)).hits(on: .opponent).count)
        }
        #expect(counts == [2, 3, 4])
    }

    @Test func drainHealsFromDamageDealt() throws {
        var me = fighter("a", material: .food)
        me.hp = 10
        var engine = BattleEngine(player: [me], opponent: [dummy()], seed: 5)
        let steps = engine.playTurn(.skill(1))
        let dealt = try #require(steps.hits(on: .opponent).first?.damage)
        let healed = steps.events.compactMap { if case .heal(.player, let amount, .drain) = $0 { amount } else { nil } }.first
        #expect(healed == Int((Double(dealt) * BattleRules.drainRatio).rounded()))
    }

    @Test func guardActsFirstBlocksAndReflects() throws {
        let slowTank = fighter("tank", material: .metal, stats: .init(hp: 300, attack: 60, defense: 60, speed: 1))
        let attacker = fighter("foe", material: .plastic, stats: .init(hp: 300, attack: 60, defense: 60, speed: 200))
        var guardedTurns = 0
        for seed in 1...30 {
            var engine = BattleEngine(player: [slowTank], opponent: [attacker], seed: UInt64(seed), opponentAI: .hard)
            let steps = engine.playTurn(.skill(1))
            #expect(steps.events.first == .move(side: .player, move: MoveInfo(name: "B", kind: .technique(.metal), skillIndex: 1)))
            guard let hit = steps.hits(on: .player).first else { continue }
            guardedTurns += 1
            #expect(hit.guarded)
            #expect(steps.events.contains { if case .selfDamage(.opponent, _, .reflect) = $0 { true } else { false } })
            // 盾只撐一回合
            #expect(!engine.activePlayer.guarding)
        }
        #expect(guardedTurns > 0)
    }

    @Test func windAlwaysStrikesFirst() {
        let slow = fighter("a", element: .wind, stats: .init(hp: 200, attack: 60, defense: 60, speed: 1))
        let fast = fighter("x", element: .fire, stats: .init(hp: 200, attack: 60, defense: 60, speed: 300))
        let engine = BattleEngine(player: [slow], opponent: [fast], seed: 1)
        #expect(engine.predictedFirst(player: .skill(0), opponent: .skill(0)) == .player)
        #expect(engine.predictedFirst(player: .skill(1), opponent: .skill(0)) == .opponent)
    }

    @Test func soakedCanFlipTurnOrder() {
        var fast = fighter("a", element: .fire, stats: .init(hp: 60, attack: 60, defense: 60, speed: 70))
        let foe = fighter("x", element: .fire, stats: .init(hp: 60, attack: 60, defense: 60, speed: 60))
        #expect(BattleEngine(player: [fast], opponent: [foe], seed: 1).predictedFirst(player: .skill(0), opponent: .skill(0)) == .player)
        fast.statuses = [StatusEffect(kind: .soaked, turns: 3)]
        #expect(BattleEngine(player: [fast], opponent: [foe], seed: 1).predictedFirst(player: .skill(0), opponent: .skill(0)) == .opponent)
    }

    @Test func chargeBoostsOnlyTheNextAttack() throws {
        let me = fighter("a", element: .thunder, material: .electronic, stats: .init(hp: 900, attack: 60, defense: 60, speed: 60))
        // 對手是中性屬性，避開相剋；會心會影響大小，所以只比預估值
        let foe = dummy(element: .light, material: .plastic)
        var engine = BattleEngine(player: [me], opponent: [foe], seed: 9)
        let plain = try #require(BattleEngine.damageRange(.skill(0), attacker: engine.activePlayer, defender: foe))
        engine.playTurn(.skill(1))
        #expect(engine.activePlayer.charged)
        // 已經蓄滿就不能再蓄
        #expect(!engine.legalActions(for: .player).contains(.skill(1)))
        let boosted = try #require(BattleEngine.damageRange(.skill(0), attacker: engine.activePlayer, defender: engine.activeOpponent))
        #expect(boosted.lowerBound > plain.upperBound)
        // 麻痺以外不會被打斷：下一招打出去後蓄能就用掉
        engine.playTurn(.skill(0))
        #expect(!engine.activePlayer.charged)
    }

    @Test func energyFillsAndUltimateSpendsIt() {
        var engine = BattleEngine(player: [fighter("a")], opponent: [dummy()], seed: 2)
        #expect(!engine.legalActions(for: .player).contains(.ultimate))
        var turns = 0
        while !engine.activePlayer.isUltimateReady && turns < 10 {
            engine.playTurn(.skill(0))
            turns += 1
        }
        #expect(turns <= 5)
        #expect(engine.legalActions(for: .player).contains(.ultimate))
        engine.playTurn(.ultimate)
        #expect(engine.activePlayer.energy < BattleRules.maxEnergy)
        #expect(engine.playerUltimates == 1)
    }

    @Test func ultimateWithoutEnergyFallsBack() {
        var engine = BattleEngine(player: [fighter("a")], opponent: [dummy()], seed: 2)
        engine.playTurn(.ultimate)
        #expect(engine.actions == [.skill(0)])
        #expect(engine.playerUltimates == 0)
    }

    @Test func switchingBringsInTheBenchAndClearsStatus() {
        var lead = fighter("a")
        lead.statuses = [StatusEffect(kind: .burn, turns: 3)]
        lead.energy = 60
        let bench = fighter("b", stats: .init(hp: 500, attack: 60, defense: 60, speed: 60))
        var engine = BattleEngine(player: [lead, bench], opponent: [dummy(speed: 300)], seed: 4)
        let events = engine.playTurn(.switchTo(1)).events
        // 換人最優先，對手的攻擊打在新上場的身上
        #expect(events.first == .switched(side: .player, index: 1))
        #expect(engine.activePlayer.id == "b")
        #expect(engine.player[0].statuses.isEmpty)
        #expect(engine.player[0].energy == 60)
        #expect(!engine.legalActions(for: .player).contains(.switchTo(1)))
    }

    @Test func faintedMembersCannotReturn() {
        var down = fighter("b")
        down.hp = 0
        var engine = BattleEngine(player: [fighter("a"), down], opponent: [dummy()], seed: 4)
        #expect(!engine.legalActions(for: .player).contains(.switchTo(1)))
        engine.playTurn(.switchTo(1))
        #expect(engine.activePlayer.id == "a")
    }

    @Test func aiOnlyPicksLegalActions() {
        for seed in 1...60 {
            let team = (0..<3).map { fighter("p\($0)", element: Omnidex.Element.allCases[(seed + $0) % 6], material: Omnidex.Material.allCases[(seed + $0 * 3) % 8]) }
            let foes = (0..<3).map { fighter("o\($0)", element: Omnidex.Element.allCases[(seed * 2 + $0) % 6], material: Omnidex.Material.allCases[(seed + $0 * 5) % 8]) }
            var engine = BattleEngine(player: team, opponent: foes, seed: UInt64(seed), playerAI: .hard, opponentAI: .easy)
            while engine.winner == nil && engine.turn < 200 {
                let action = engine.chooseAction(for: .player)
                #expect(engine.legalActions(for: .player).contains(action))
                engine.playTurn(action)
            }
            #expect(engine.winner != nil, "種子 \(seed) 打不完")
        }
    }

    @Test func estimateMatchesRealDamage() throws {
        let me = fighter("a", element: .fire), foe = dummy(element: .wind, material: .fabric)
        let range = try #require(BattleEngine.damageRange(.skill(0), attacker: me, defender: foe))
        for seed in 1...40 {
            var engine = BattleEngine(player: [me], opponent: [foe], seed: UInt64(seed))
            guard let hit = engine.playTurn(.skill(0)).hits(on: .opponent).first, !hit.critical else { continue }
            #expect(range.contains(hit.damage))
        }
        #expect(BattleEngine.damageRange(.skill(2), attacker: me, defender: foe) == nil)
    }
}

/// 平衡：同樣能力值時，沒有哪種材質特別吃香；比較會打的 AI 真的比較會贏
struct BattleBalanceTests {
    @Test func materialsAreEvenAtEqualStats() {
        var wins: [Omnidex.Material: Int] = [:], games: [Omnidex.Material: Int] = [:]
        var seed: UInt64 = 0
        for a in Omnidex.Material.allCases {
            for b in Omnidex.Material.allCases where a != b {
                for i in 0..<18 {
                    seed += 1
                    let left = fighter("a", element: Omnidex.Element.allCases[i % 6], material: a)
                    let right = fighter("b", element: Omnidex.Element.allCases[(i / 3 + i) % 6], material: b)
                    var engine = BattleEngine(player: [left], opponent: [right], seed: seed)
                    engine.autoPlay()
                    games[a, default: 0] += 1
                    games[b, default: 0] += 1
                    wins[Brawl.decide(engine) == .player ? a : b, default: 0] += 1
                }
            }
        }
        for material in Omnidex.Material.allCases {
            let rate = Double(wins[material, default: 0]) / Double(games[material, default: 1])
            #expect((0.35...0.66).contains(rate), "\(material) 勝率 \(rate)")
        }
    }

    @Test func fightsLastAFewTurns() {
        var turns = 0
        for seed in 1...200 {
            var engine = BattleEngine(
                player: [fighter("a", element: Omnidex.Element.allCases[seed % 6], material: Omnidex.Material.allCases[seed % 8])],
                opponent: [fighter("x", element: Omnidex.Element.allCases[(seed / 6) % 6], material: Omnidex.Material.allCases[(seed / 8) % 8])],
                seed: UInt64(seed)
            )
            engine.autoPlay()
            turns += engine.turn
        }
        let average = Double(turns) / 200
        #expect((3...5.5).contains(average), "平均 \(average) 回合")
    }

    @Test func hardAIBeatsEasyAI() {
        var wins = 0
        let rounds = 150
        for seed in 1...rounds {
            let left = (0..<3).map { fighter("p\($0)", element: Omnidex.Element.allCases[(seed + $0 * 7) % 6], material: Omnidex.Material.allCases[(seed * 3 + $0 * 5) % 8]) }
            let right = (0..<3).map { fighter("o\($0)", element: Omnidex.Element.allCases[(seed + ($0 + 3) * 7) % 6], material: Omnidex.Material.allCases[(seed * 3 + ($0 + 3) * 5) % 8]) }
            // 左右交換再打一次，抵銷隊伍強弱
            for (mine, theirs) in [(left, right), (right, left)] {
                var engine = BattleEngine(player: mine, opponent: theirs, seed: UInt64(seed), playerAI: .hard, opponentAI: .easy)
                engine.autoPlay()
                if engine.winner == .player { wins += 1 }
            }
        }
        #expect(Double(wins) / Double(rounds * 2) > 0.55)
    }

    @Test func opponentsGetSmarterHigherUp() {
        #expect(BattleAI.level(kind: .npc, towerFloor: nil, teamLevel: 10) == .easy)
        #expect(BattleAI.level(kind: .npc, towerFloor: nil, teamLevel: 21) == .normal)
        #expect(BattleAI.level(kind: .doctor, towerFloor: nil, teamLevel: 26) == .hard)
        #expect(BattleAI.level(kind: .npc, towerFloor: 3, teamLevel: 5) == .easy)
        #expect(BattleAI.level(kind: .npc, towerFloor: 15, teamLevel: 20) == .hard)
        #expect(BattleAI.level(kind: .npc, towerFloor: 40, teamLevel: 40) == .hard)
    }
}
