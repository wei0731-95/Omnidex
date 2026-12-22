import Foundation

enum BattleSide: String, Codable, Sendable {
    case player, opponent
    var other: BattleSide { self == .player ? .opponent : .player }
}

/// 戰鬥中的一隻物靈（不依賴 SwiftData，方便測試與重播）
struct Combatant: Identifiable, Sendable, Hashable {
    var id: String
    var name: String
    var species: String
    var element: Element
    var material: Material
    var rarity: Rarity
    var isShiny: Bool
    var level: Int
    var maxHP: Int
    var hp: Int
    var attack: Int
    var defense: Int
    var speed: Int
    var skills: [Skill]
    var healsLeft: Int = BattleEngine.healLimit
    var artAssetName: String?
    var artData: Data?

    // 只在戰鬥中存在的狀態（不存檔）
    var energy = 0
    var statuses: [StatusEffect] = []
    /// 電子的超頻：下一招攻擊威力加倍
    var charged = false
    /// 金屬的鐵壁：這回合受到的傷害減少並反彈
    var guarding = false
    var usedGuard = false
    var guardedLastTurn = false
    /// 上次出手之後受到的傷害（塑膠的回彈用）
    var damageSinceAction = 0

    var isFainted: Bool { hp <= 0 }
    var hpFraction: Double { maxHP > 0 ? Double(max(0, hp)) / Double(maxHP) : 0 }

    init(
        id: String, name: String, species: String, element: Element, material: Material, rarity: Rarity,
        isShiny: Bool, level: Int, stats: MonsterStats, skills: [Skill], artAssetName: String? = nil, artData: Data? = nil
    ) {
        self.id = id
        self.name = name
        self.species = species
        self.element = element
        self.material = material
        self.rarity = rarity
        self.isShiny = isShiny
        self.level = level
        self.maxHP = BattleEngine.maxHP(hpStat: stats.hp, level: level)
        self.hp = maxHP
        self.attack = stats.attack
        self.defense = stats.defense
        self.speed = stats.speed
        self.skills = skills
        self.artAssetName = artAssetName
        self.artData = artData
    }
}

enum BattleEvent: Equatable, Sendable {
    case move(side: BattleSide, move: MoveInfo)
    /// `hit` / `of`：連擊的第幾段 / 共幾段
    case hit(target: BattleSide, damage: Int, multiplier: Double, weakness: Bool, critical: Bool, guarded: Bool, hit: Int, of: Int)
    case heal(side: BattleSide, amount: Int, cause: HealCause)
    case selfDamage(side: BattleSide, amount: Int, cause: SelfDamageCause)
    case statusApplied(side: BattleSide, status: StatusKind)
    case statusEnded(side: BattleSide, status: StatusKind)
    case cleansed(side: BattleSide)
    case guardUp(side: BattleSide, success: Bool)
    case charged(side: BattleSide)
    case paralyzed(side: BattleSide)
    case ultimateReady(side: BattleSide)
    case faint(side: BattleSide)
    case sendOut(side: BattleSide, index: Int)
    case switched(side: BattleSide, index: Int)
    case finished(winner: BattleSide)
}

/// 某個事件發生當下的戰場（畫面照著這份同步，不用自己推算血量、能量、狀態）
struct BattleSnapshot: Sendable {
    var player: [Combatant]
    var opponent: [Combatant]
    var playerIndex: Int
    var opponentIndex: Int

    func team(_ side: BattleSide) -> [Combatant] { side == .player ? player : opponent }
    func index(_ side: BattleSide) -> Int { side == .player ? playerIndex : opponentIndex }
    func active(_ side: BattleSide) -> Combatant { team(side)[index(side)] }
}

struct BattleStep: Sendable {
    var event: BattleEvent
    var state: BattleSnapshot
}

/// 回合制戰鬥規則：
/// - 雙方各 1～3 隻；換人、先制招最先，其次比速度
/// - 傷害 = 威力 × 攻防比 × 相剋倍率 × 材質弱點 × 會心 × 隨機 0.9–1.1
/// - 屬性技、材質技各有效果（見 `BattleRules`），能量集滿可放必殺技
/// - 同一場戰鬥用固定亂數種子，雙方選擇相同時結果一致
struct BattleEngine: Sendable {
    static let healLimit = 2
    static let damageScale = 0.42
    static let healRatio = 0.3

    private(set) var player: [Combatant]
    private(set) var opponent: [Combatant]
    private(set) var playerIndex = 0
    private(set) var opponentIndex = 0
    private(set) var winner: BattleSide?
    private(set) var turn = 0
    private(set) var playerSuperEffective = 0
    private(set) var playerCriticals = 0
    private(set) var playerUltimates = 0
    private(set) var actions: [BattleAction] = []
    private(set) var lastAction: [BattleSide: BattleAction] = [:]
    let seed: UInt64
    var playerAI: BattleAI.Level
    var opponentAI: BattleAI.Level
    /// AI 也要用同一個亂數來源，重播才會一致
    var rng: SeededGenerator
    private var steps: [BattleStep] = []
    private var recording = true

    init(player: [Combatant], opponent: [Combatant], seed: UInt64, playerAI: BattleAI.Level = .normal, opponentAI: BattleAI.Level = .normal) {
        precondition(!player.isEmpty && !opponent.isEmpty)
        self.player = player
        self.opponent = opponent
        self.seed = seed
        self.playerAI = playerAI
        self.opponentAI = opponentAI
        self.rng = SeededGenerator(seed: seed)
    }

    static func maxHP(hpStat: Int, level: Int) -> Int {
        Int((Double(hpStat) * 1.5).rounded()) + level * 2
    }

    var activePlayer: Combatant { player[playerIndex] }
    var activeOpponent: Combatant { opponent[opponentIndex] }

    func active(_ side: BattleSide) -> Combatant { side == .player ? activePlayer : activeOpponent }
    func team(_ side: BattleSide) -> [Combatant] { side == .player ? player : opponent }
    func activeIndex(_ side: BattleSide) -> Int { side == .player ? playerIndex : opponentIndex }

    var snapshot: BattleSnapshot {
        BattleSnapshot(player: player, opponent: opponent, playerIndex: playerIndex, opponentIndex: opponentIndex)
    }

    /// 我方擊倒數 / 對方擊倒數
    var playerKOs: Int { opponent.filter(\.isFainted).count }
    var opponentKOs: Int { player.filter(\.isFainted).count }

    // MARK: 相剋

    struct Matchup: Equatable, Sendable {
        var multiplier: Double
        var weakness: Bool
        var total: Double { multiplier * (weakness ? 1.25 : 1) }
        static let neutral = Matchup(multiplier: 1, weakness: false)
    }

    static func matchup(element: Element?, defender: Combatant) -> Matchup {
        guard let element else { return .neutral }
        return Matchup(multiplier: element.multiplier(against: defender.element), weakness: element == defender.material.weakness)
    }

    static func matchup(skill: Skill, defender: Combatant) -> Matchup {
        guard !skill.isHealing else { return .neutral }
        return matchup(element: skill.element, defender: defender)
    }

    /// 基本傷害（不含會心、隨機、招式效果），測試與預估用
    static func expectedDamage(skill: Skill, attacker: Combatant, defender: Combatant) -> Double {
        guard !skill.isHealing else { return 0 }
        let ratio = attacker.effectiveAttack / defender.effectiveDefense
        return Double(skill.power) * ratio * matchup(skill: skill, defender: defender).total * damageScale
    }

    // MARK: 可以做的事

    func legalActions(for side: BattleSide) -> [BattleAction] {
        let me = active(side)
        var result: [BattleAction] = []
        for (index, skill) in me.skills.enumerated() {
            if skill.isHealing && me.healsLeft <= 0 { continue }
            if BattleRules.kind(of: skill, owner: me) == .technique(.electronic) && me.charged { continue }
            result.append(.skill(index))
        }
        if me.isUltimateReady { result.append(.ultimate) }
        let members = team(side)
        for index in members.indices where index != activeIndex(side) && !members[index].isFainted {
            result.append(.switchTo(index))
        }
        if result.isEmpty { result.append(.skill(0)) }
        return result
    }

    /// 本回合誰先動（給畫面預告用；同速時顯示 nil）
    func predictedFirst(player playerAction: BattleAction, opponent opponentAction: BattleAction) -> BattleSide? {
        let p = priority(playerAction, side: .player)
        let o = priority(opponentAction, side: .opponent)
        if p != o { return p > o ? .player : .opponent }
        let ps = activePlayer.effectiveSpeed
        let os = activeOpponent.effectiveSpeed
        if ps == os { return nil }
        return ps > os ? .player : .opponent
    }

    private func priority(_ action: BattleAction, side: BattleSide) -> Int {
        switch action {
        case .switchTo: return 3
        case .ultimate: return 0
        case .skill:
            guard let info = BattleRules.move(action, for: active(side)) else { return 0 }
            return BattleRules.isPriority(info.kind) ? 1 : 0
        }
    }

    // MARK: 回合

    /// 玩家選擇 `action`，雙方各行動一次，回傳本回合每個事件與當下的戰場。
    @discardableResult
    mutating func playTurn(_ action: BattleAction) -> [BattleStep] {
        guard winner == nil else { return [] }
        turn += 1
        steps = []
        let playerAction = sanitized(action, side: .player)
        actions.append(playerAction)
        let opponentAction = sanitized(chooseAction(for: .opponent), side: .opponent)

        let playerFirst: Bool
        if let first = predictedFirst(player: playerAction, opponent: opponentAction) {
            playerFirst = first == .player
        } else {
            playerFirst = Bool.random(using: &rng)
        }
        let order: [(BattleSide, BattleAction)] = playerFirst
            ? [(.player, playerAction), (.opponent, opponentAction)]
            : [(.opponent, opponentAction), (.player, playerAction)]

        for (side, action) in order {
            guard winner == nil, !active(side).isFainted else { continue }
            lastAction[side] = action
            if case .switchTo(let index) = action {
                performSwitch(side: side, to: index)
                continue
            }
            guard !active(side.other).isFainted else { continue }
            perform(side: side, action: action)
        }

        endOfTurn()
        resolveFaints()
        return steps
    }

    /// 自動對戰（測試、勝率模擬用）：玩家也交給 AI，不記錄畫面用的快照
    mutating func autoPlay(maxTurns: Int = 200) {
        recording = false
        while winner == nil && turn < maxTurns {
            _ = playAutoTurn()
        }
        recording = true
    }

    /// 觀戰、自動戰鬥用的一回合：雙方都由 AI 出招
    @discardableResult
    mutating func playAutoTurn() -> [BattleStep] {
        let choice = chooseAction(for: .player)
        return playTurn(choice)
    }

    private func sanitized(_ action: BattleAction, side: BattleSide) -> BattleAction {
        legalActions(for: side).contains(action) ? action : fallbackAction(for: side)
    }

    private func fallbackAction(for side: BattleSide) -> BattleAction {
        let me = active(side)
        let index = me.skills.indices.first { BattleRules.kind(of: me.skills[$0], owner: me).isAttack } ?? 0
        return .skill(index)
    }

    // MARK: 行動

    private mutating func performSwitch(side: BattleSide, to index: Int) {
        update(side) { $0.clearVolatile() }
        if side == .player { playerIndex = index } else { opponentIndex = index }
        emit(.switched(side: side, index: index))
    }

    private mutating func perform(side: BattleSide, action: BattleAction) {
        let me = active(side)
        guard let info = BattleRules.move(action, for: me) else { return }

        if me.has(.paralysis), Double.random(in: 0..<1, using: &rng) < BattleRules.paralysisSkip {
            emit(.paralyzed(side: side))
            return
        }

        if case .ultimate = info.kind { update(side) { $0.energy = 0 } }
        emit(.move(side: side, move: info))
        let power = Double(me.skills[safe: info.skillIndex ?? -1]?.power ?? 0)
        var dealt = 0
        var hardHit = false

        switch info.kind {
        case .recover:
            recover(side: side)

        case .elemental(let element):
            let factor = element == .wind ? BattleRules.windPowerFactor : 1
            let result = strike(from: side, power: power * factor, element: element, critChance: critChance(side))
            dealt = result.damage
            hardHit = result.hard
            if side == .player && result.superEffective { playerSuperEffective += 1 }
            elementalAftermath(side: side, element: element, dealt: dealt, guaranteed: false)

        case .ultimate(let element):
            let result = strike(from: side, power: BattleRules.ultimatePower, element: element, critChance: critChance(side), pierce: BattleRules.ultimatePierce)
            dealt = result.damage
            hardHit = result.hard
            if side == .player {
                playerUltimates += 1
                if result.superEffective { playerSuperEffective += 1 }
            }
            elementalAftermath(side: side, element: element, dealt: dealt, guaranteed: true)

        case .technique(let material):
            let result = technique(material, side: side, power: power)
            dealt = result.damage
            hardHit = result.hard
        }

        if info.kind.isAttack { update(side) { $0.charged = false } }
        if case .ultimate = info.kind {} else {
            let bonus = info.kind == .technique(.electronic) ? BattleRules.energyFromCharge : 0
            gainEnergy(side, BattleRules.energyPerAction + bonus)
        }
        update(side) { $0.damageSinceAction = 0 }
        if dealt > 0 {
            gainEnergy(side.other, BattleRules.energyWhenHit + (hardHit ? BattleRules.energyWhenHitHard : 0))
        }
    }

    private struct StrikeResult {
        var damage = 0
        var hard = false
        var superEffective = false
    }

    private func critChance(_ side: BattleSide) -> Double {
        let ratio = active(side).effectiveSpeed / max(1, active(side.other).effectiveSpeed)
        return BattleRules.baseCrit + min(BattleRules.speedCritBonus, max(0, ratio - 1) * 0.1)
    }

    /// 打一下。連擊的每一段各呼叫一次。
    private mutating func strike(
        from side: BattleSide, power: Double, element: Element?, critChance: Double,
        pierce: Double = 0, hit: Int = 1, of count: Int = 1
    ) -> StrikeResult {
        let attacker = active(side)
        let defender = active(side.other)
        guard !defender.isFainted, !attacker.isFainted else { return StrikeResult() }
        let matchup = Self.matchup(element: element, defender: defender)
        let critical = Double.random(in: 0..<1, using: &rng) < critChance
        let roll = Double.random(in: 0.9...1.1, using: &rng)
        var raw = power * attacker.effectiveAttack / (defender.effectiveDefense * (1 - pierce))
        raw *= matchup.total * Self.damageScale * roll
        if critical { raw *= BattleRules.critMultiplier }
        if attacker.charged { raw *= BattleRules.chargeMultiplier }
        let guarded = defender.guarding
        let damage = max(1, Int((guarded ? raw * (1 - BattleRules.guardReduction) : raw).rounded()))
        let applied = min(damage, defender.hp)
        update(side.other) {
            $0.hp = max(0, $0.hp - damage)
            $0.damageSinceAction += applied
        }
        if side == .player && critical { playerCriticals += 1 }
        emit(.hit(target: side.other, damage: damage, multiplier: matchup.multiplier, weakness: matchup.weakness,
                  critical: critical, guarded: guarded, hit: hit, of: count))
        if active(side.other).isFainted { emit(.faint(side: side.other)) }
        if guarded {
            hurt(side, amount: max(1, Int((raw * BattleRules.guardReflect).rounded())), cause: .reflect)
        }
        return StrikeResult(damage: applied, hard: matchup.total > 1, superEffective: matchup.multiplier > 1)
    }

    private mutating func elementalAftermath(side: BattleSide, element: Element, dealt: Int, guaranteed: Bool) {
        guard dealt > 0 else { return }
        if element == .light {
            restore(side, amount: Int((Double(dealt) * BattleRules.holyHealRatio).rounded()), cause: .holy)
        }
        if let status = BattleRules.inflicts(element) {
            let roll = Double.random(in: 0..<1, using: &rng)
            if guaranteed || roll < BattleRules.statusChance { inflict(status, on: side.other) }
        }
    }

    private mutating func technique(_ material: Material, side: BattleSide, power: Double) -> StrikeResult {
        let crit = critChance(side)
        switch material {
        case .metal:
            let success = !active(side).guardedLastTurn || Double.random(in: 0..<1, using: &rng) < BattleRules.guardRepeatChance
            update(side) {
                $0.guarding = success
                $0.usedGuard = true
            }
            emit(.guardUp(side: side, success: success))
            return strike(from: side, power: power * BattleRules.guardStrikeFactor, element: nil, critChance: crit)

        case .fabric:
            let faster = active(side).effectiveSpeed > active(side.other).effectiveSpeed
            let result = strike(from: side, power: power * BattleRules.bindStrikeFactor, element: nil,
                                critChance: faster ? BattleRules.bindFastCrit : crit)
            if result.damage > 0 { inflict(.bind, on: side.other) }
            return result

        case .paperWood:
            let count = Int.random(in: BattleRules.multiHitRange, using: &rng)
            var total = StrikeResult()
            for hit in 1...count {
                guard !active(side.other).isFainted, !active(side).isFainted else { break }
                let result = strike(from: side, power: power * BattleRules.multiHitFactor, element: nil, critChance: crit, hit: hit, of: count)
                total.damage += result.damage
            }
            return total

        case .plastic:
            let me = active(side)
            let taken = Double(me.damageSinceAction) / Double(max(1, me.maxHP))
            let factor = 1 + min(1, taken * BattleRules.reboundScale)
            return strike(from: side, power: power * factor, element: nil, critChance: crit)

        case .glassCeramic:
            let result = strike(from: side, power: power * BattleRules.glassStrikeFactor, element: nil, critChance: BattleRules.glassCrit)
            if result.damage > 0 {
                hurt(side, amount: max(1, Int((Double(result.damage) * BattleRules.glassRecoil).rounded())), cause: .recoil)
            }
            return result

        case .food:
            let result = strike(from: side, power: power * BattleRules.drainStrikeFactor, element: nil, critChance: crit)
            restore(side, amount: Int((Double(result.damage) * BattleRules.drainRatio).rounded()), cause: .drain)
            return result

        case .plant:
            let result = strike(from: side, power: power * BattleRules.leechStrikeFactor, element: nil, critChance: crit)
            if result.damage > 0 { inflict(.leech, on: side.other) }
            return result

        case .electronic:
            update(side) { $0.charged = true }
            emit(.charged(side: side))
            return StrikeResult()
        }
    }

    private mutating func recover(side: BattleSide) {
        let me = active(side)
        let amount = min(me.maxHP - me.hp, Int((Double(me.maxHP) * Self.healRatio).rounded()))
        let hadStatus = !me.statuses.isEmpty
        update(side) {
            $0.hp += amount
            $0.healsLeft -= 1
            $0.statuses = []
        }
        emit(.heal(side: side, amount: amount, cause: .skill))
        if hadStatus { emit(.cleansed(side: side)) }
    }

    // MARK: 小工具

    private mutating func inflict(_ status: StatusKind, on side: BattleSide) {
        let target = active(side)
        guard !target.isFainted, !target.has(status) else { return }
        update(side) { $0.statuses.append(StatusEffect(kind: status, turns: BattleRules.duration(status))) }
        emit(.statusApplied(side: side, status: status))
    }

    private mutating func hurt(_ side: BattleSide, amount: Int, cause: SelfDamageCause) {
        guard !active(side).isFainted, amount > 0 else { return }
        update(side) { $0.hp = max(0, $0.hp - amount) }
        emit(.selfDamage(side: side, amount: amount, cause: cause))
        if active(side).isFainted { emit(.faint(side: side)) }
    }

    private mutating func restore(_ side: BattleSide, amount: Int, cause: HealCause) {
        let me = active(side)
        let healed = min(amount, me.maxHP - me.hp)
        guard !me.isFainted, healed > 0 else { return }
        update(side) { $0.hp += healed }
        emit(.heal(side: side, amount: healed, cause: cause))
    }

    private mutating func gainEnergy(_ side: BattleSide, _ amount: Int) {
        let before = active(side).energy
        guard !active(side).isFainted, before < BattleRules.maxEnergy else { return }
        let after = min(BattleRules.maxEnergy, before + amount)
        update(side) { $0.energy = after }
        if after >= BattleRules.maxEnergy { emit(.ultimateReady(side: side)) }
    }

    // MARK: 回合結束

    private mutating func endOfTurn() {
        for side in [BattleSide.player, .opponent] {
            let me = active(side)
            guard winner == nil, !me.isFainted else { continue }
            if me.has(.burn) {
                hurt(side, amount: max(1, Int((Double(me.maxHP) * BattleRules.burnRatio).rounded())), cause: .burn)
            }
            if me.has(.leech), !active(side).isFainted {
                let amount = min(active(side).hp, max(1, Int((Double(me.maxHP) * BattleRules.leechRatio).rounded())))
                hurt(side, amount: amount, cause: .leech)
                restore(side.other, amount: amount, cause: .leech)
            }
        }
        for side in [BattleSide.player, .opponent] {
            guard !active(side).isFainted else { continue }
            var ended: [StatusKind] = []
            update(side) { me in
                for index in me.statuses.indices { me.statuses[index].turns -= 1 }
                ended = me.statuses.filter { $0.turns <= 0 }.map(\.kind)
                me.statuses.removeAll { $0.turns <= 0 }
                me.guardedLastTurn = me.usedGuard
                me.usedGuard = false
                me.guarding = false
            }
            for status in ended { emit(.statusEnded(side: side, status: status)) }
        }
    }

    /// 倒下的一方換下一隻；沒有下一隻就分出勝負
    private mutating func resolveFaints() {
        for side in [BattleSide.opponent, .player] where active(side).isFainted {
            let members = team(side)
            if let next = members.indices.first(where: { !members[$0].isFainted }) {
                if side == .player { playerIndex = next } else { opponentIndex = next }
                emit(.sendOut(side: side, index: next))
            } else {
                winner = side.other
                emit(.finished(winner: side.other))
                break
            }
        }
    }

    private mutating func update(_ side: BattleSide, _ body: (inout Combatant) -> Void) {
        if side == .player { body(&player[playerIndex]) } else { body(&opponent[opponentIndex]) }
    }

    private mutating func emit(_ event: BattleEvent) {
        guard recording else { return }
        steps.append(BattleStep(event: event, state: snapshot))
    }

    static func teamPower(_ team: [Combatant]) -> Int {
        team.reduce(0) { $0 + Progression.power(stats: MonsterStats(hp: $1.maxHP, attack: $1.attack, defense: $1.defense, speed: $1.speed), level: $1.level) }
    }
}
