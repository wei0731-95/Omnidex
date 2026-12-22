import Foundation

/// 出招 AI：替每個能做的行動打分數（單位大約是「對手少掉的 HP」），挑最高的。
/// 簡單的 AI 會常常亂出招、不換人；困難的會算計蓄能、架盾、換人。
enum BattleAI {
    enum Level: Sendable, Hashable {
        case easy, normal, hard

        /// 有多少機率不想了直接亂出招
        var noise: Double {
            switch self {
            case .easy: 0.5
            case .normal: 0.12
            case .hard: 0
            }
        }
    }

    /// 對戰設定 → AI 難度
    static func level(kind: OpponentKind, towerFloor: Int?, teamLevel: Int) -> Level {
        if let floor = towerFloor {
            if Tower.isBoss(floor) && floor >= 10 { return .hard }
            return floor < 10 ? .easy : floor < 30 ? .normal : .hard
        }
        switch kind {
        case .doctor: return .hard
        case .friend: return .normal
        case .npc: return teamLevel <= 10 ? .easy : .normal
        }
    }
}

extension BattleEngine {
    mutating func chooseAction(for side: BattleSide) -> BattleAction {
        let level = side == .player ? playerAI : opponentAI
        let options = legalActions(for: side)
        let moves = options.filter {
            if case .switchTo = $0 { return false }
            return true
        }
        if Double.random(in: 0..<1, using: &rng) < level.noise, let pick = moves.randomElement(using: &rng) {
            return pick
        }
        var best = moves.first ?? options[0]
        var bestScore = -Double.infinity
        for action in options {
            let value = score(action, side: side, level: level)
            if value > bestScore {
                bestScore = value
                best = action
            }
        }
        return best
    }

    func score(_ action: BattleAction, side: BattleSide, level: BattleAI.Level) -> Double {
        let me = active(side)
        let foe = active(side.other)
        switch action {
        case .switchTo(let index):
            return switchScore(to: index, side: side, level: level)

        case .ultimate:
            let damage = Self.moveDamage(.ultimate(me.element), power: BattleRules.ultimatePower, attacker: me, defender: foe)
            var value = Self.damageValue(damage, foe: foe) + 4
            if let status = BattleRules.inflicts(me.element) { value += statusValue(status, on: foe, by: me) }
            if me.element == .light { value += min(damage, Double(foe.hp)) * BattleRules.holyHealRatio * missingFactor(me) }
            // 對手的鐵壁沒在冷卻，困難的 AI 會擔心必殺被擋
            if level == .hard, foe.material == .metal, !foe.guardedLastTurn { value *= 0.85 }
            return value

        case .skill(let index):
            guard let skill = me.skills[safe: index] else { return -1 }
            let kind = BattleRules.kind(of: skill, owner: me)
            let power = Double(skill.power)
            let damage = Self.moveDamage(kind, power: power, attacker: me, defender: foe)
            switch kind {
            case .recover:
                let missing = Double(me.maxHP - me.hp)
                let amount = min(missing, Double(me.maxHP) * BattleEngine.healRatio)
                var urgency = me.hpFraction < 0.35 ? 1.4 : me.hpFraction < 0.6 ? 0.7 : 0.25
                if threat(from: foe, to: me) >= Double(me.hp) + amount { urgency *= 0.3 }
                let cleanse = me.statuses.reduce(0.0) { $0 + statusValue($1.kind, on: me, by: foe) * Double($1.turns) / 3 }
                return amount * urgency + cleanse * 0.8

            case .elemental(let element):
                var value = Self.damageValue(damage, foe: foe)
                if let status = BattleRules.inflicts(element) {
                    value += statusValue(status, on: foe, by: me) * BattleRules.statusChance
                }
                if element == .light { value += min(damage, Double(foe.hp)) * BattleRules.holyHealRatio * missingFactor(me) }
                // 疾風先制：自己比較慢又能收掉對手時特別值錢
                if element == .wind, damage >= Double(foe.hp), foe.effectiveSpeed >= me.effectiveSpeed { value += 15 }
                return value

            case .technique(let material):
                switch material {
                case .metal:
                    let success = me.guardedLastTurn ? BattleRules.guardRepeatChance : 1
                    let blocked = threat(from: foe, to: me) * (BattleRules.guardReduction + BattleRules.guardReflect) * success * 0.55
                    return Self.damageValue(damage, foe: foe) + blocked
                case .fabric:
                    return Self.damageValue(damage, foe: foe) + statusValue(.bind, on: foe, by: me)
                case .plant:
                    return Self.damageValue(damage, foe: foe) + statusValue(.leech, on: foe, by: me)
                case .food:
                    return Self.damageValue(damage, foe: foe) + min(damage * BattleRules.drainRatio, Double(me.maxHP - me.hp))
                case .glassCeramic:
                    let recoil = damage * BattleRules.glassRecoil * (me.hpFraction < 0.25 ? 3 : 0.5)
                    return Self.damageValue(damage, foe: foe) - recoil
                case .electronic:
                    // 撐不到下一回合就別蓄能
                    if threat(from: foe, to: me) >= Double(me.hp) { return 0 }
                    var next = me
                    next.charged = true
                    next.energy = min(BattleRules.maxEnergy, me.energy + BattleRules.energyPerAction + BattleRules.energyFromCharge)
                    let bestNext = Self.bestDamage(from: next, to: foe)
                    let plain = Self.bestDamage(from: me, to: foe)
                    return max(0, bestNext - plain) * 0.75
                case .paperWood, .plastic:
                    return Self.damageValue(damage, foe: foe)
                }

            case .ultimate:
                return Self.damageValue(damage, foe: foe)
            }
        }
    }

    // MARK: 換人

    private func switchScore(to index: Int, side: BattleSide, level: BattleAI.Level) -> Double {
        guard level != .easy, let candidate = team(side)[safe: index], !candidate.isFainted else { return -.infinity }
        if case .switchTo = lastAction[side] { return -.infinity }
        let me = active(side)
        let foe = active(side.other)

        // 用「幾回合打倒對方」比較誰佔上風
        func edge(_ fighter: Combatant, takesFreeHit: Bool) -> Double {
            let dealt = max(1, Self.bestDamage(from: fighter, to: foe))
            let taken = max(1, threat(from: foe, to: fighter))
            let hp = Double(fighter.hp) - (takesFreeHit ? taken : 0)
            guard hp > 0 else { return -10 }
            return hp / taken - Double(foe.hp) / dealt
        }
        let gain = edge(candidate, takesFreeHit: true) - edge(me, takesFreeHit: false)
        guard gain > 1 else { return -.infinity }
        let relief = me.statuses.reduce(0.0) { $0 + statusValue($1.kind, on: me, by: foe) } * 0.5
        let scale = Self.bestDamage(from: me, to: foe)
        return gain * scale * (level == .hard ? 1 : 0.7) + relief - 10
    }

    // MARK: 估算

    /// 對手下一招最痛能打多少
    func threat(from attacker: Combatant, to defender: Combatant) -> Double {
        Self.bestDamage(from: attacker, to: defender)
    }

    static func bestDamage(from attacker: Combatant, to defender: Combatant) -> Double {
        var best = 0.0
        for skill in attacker.skills where !skill.isHealing {
            best = max(best, moveDamage(BattleRules.kind(of: skill, owner: attacker), power: Double(skill.power), attacker: attacker, defender: defender))
        }
        if attacker.isUltimateReady {
            best = max(best, moveDamage(.ultimate(attacker.element), power: BattleRules.ultimatePower, attacker: attacker, defender: defender))
        }
        return best
    }

    /// 給玩家看的預估傷害範圍（不含會心、對手的防守）；不會造成傷害的行動回傳 nil
    static func damageRange(_ action: BattleAction, attacker: Combatant, defender: Combatant) -> ClosedRange<Int>? {
        guard let move = BattleRules.move(action, for: attacker), move.kind.isAttack else { return nil }
        let power = Double(attacker.skills[safe: move.skillIndex ?? -1]?.power ?? 0)
        // 期望值裡含會心，先除掉
        var crit = BattleRules.baseCrit
        if move.kind == .technique(.glassCeramic) { crit = BattleRules.glassCrit }
        if move.kind == .technique(.fabric), attacker.effectiveSpeed > defender.effectiveSpeed { crit = BattleRules.bindFastCrit }
        let base = moveDamage(move.kind, power: power, attacker: attacker, defender: defender) / (1 + crit * (BattleRules.critMultiplier - 1))
        var low = base * 0.9, high = base * 1.1
        if move.kind == .technique(.paperWood) {
            let average = Double(BattleRules.multiHitRange.lowerBound + BattleRules.multiHitRange.upperBound) / 2
            low *= Double(BattleRules.multiHitRange.lowerBound) / average
            high *= Double(BattleRules.multiHitRange.upperBound) / average
        }
        let lower = max(1, Int(low.rounded()))
        return lower...max(lower, Int(high.rounded()))
    }

    /// 一招的期望傷害（含會心、蓄能、連擊平均段數）
    static func moveDamage(_ kind: MoveKind, power: Double, attacker: Combatant, defender: Combatant) -> Double {
        func estimate(_ power: Double, element: Element?, crit: Double = BattleRules.baseCrit, pierce: Double = 0) -> Double {
            let ratio = attacker.effectiveAttack / (defender.effectiveDefense * (1 - pierce))
            let matchup = BattleEngine.matchup(element: element, defender: defender).total
            let critFactor = 1 + crit * (BattleRules.critMultiplier - 1)
            return power * ratio * matchup * damageScale * critFactor * (attacker.charged ? BattleRules.chargeMultiplier : 1)
        }
        switch kind {
        case .recover:
            return 0
        case .elemental(let element):
            return estimate(power * (element == .wind ? BattleRules.windPowerFactor : 1), element: element)
        case .ultimate(let element):
            return estimate(BattleRules.ultimatePower, element: element, pierce: BattleRules.ultimatePierce)
        case .technique(let material):
            switch material {
            case .metal: return estimate(power * BattleRules.guardStrikeFactor, element: nil)
            case .fabric:
                let faster = attacker.effectiveSpeed > defender.effectiveSpeed
                return estimate(power * BattleRules.bindStrikeFactor, element: nil, crit: faster ? BattleRules.bindFastCrit : BattleRules.baseCrit)
            case .paperWood:
                let average = Double(BattleRules.multiHitRange.lowerBound + BattleRules.multiHitRange.upperBound) / 2
                return estimate(power * BattleRules.multiHitFactor * average, element: nil)
            case .plastic:
                let taken = Double(attacker.damageSinceAction) / Double(max(1, attacker.maxHP))
                return estimate(power * (1 + min(1, taken * BattleRules.reboundScale)), element: nil)
            case .glassCeramic: return estimate(power * BattleRules.glassStrikeFactor, element: nil, crit: BattleRules.glassCrit)
            case .food: return estimate(power * BattleRules.drainStrikeFactor, element: nil)
            case .plant: return estimate(power * BattleRules.leechStrikeFactor, element: nil)
            case .electronic: return 0
            }
        }
    }

    /// 打得掉對手的招額外加分
    private static func damageValue(_ damage: Double, foe: Combatant) -> Double {
        let hp = Double(foe.hp)
        return min(damage, hp) + (damage >= hp ? hp * 0.6 + 20 : 0)
    }

    private func missingFactor(_ me: Combatant) -> Double {
        me.hp < me.maxHP ? 1 : 0
    }

    /// 讓 `target` 中這個異常大約值多少 HP
    private func statusValue(_ status: StatusKind, on target: Combatant, by source: Combatant) -> Double {
        guard !target.has(status), !target.isFainted else { return 0 }
        let maxHP = Double(target.maxHP)
        let turns = Double(BattleRules.duration(status))
        let lifetime = min(1, target.hpFraction * 1.5)
        let value: Double
        switch status {
        case .burn:
            value = maxHP * BattleRules.burnRatio * turns
        case .leech:
            value = maxHP * BattleRules.leechRatio * turns * 2
        case .paralysis:
            value = threat(from: target, to: source) * BattleRules.paralysisSkip * turns
        case .fear:
            value = threat(from: target, to: source) * (1 - BattleRules.fearAttack) * turns
        case .soaked, .bind:
            let factor = status == .soaked ? BattleRules.soakedSpeed : BattleRules.bindSpeed
            let flips = target.effectiveSpeed > source.effectiveSpeed && target.effectiveSpeed * factor < source.effectiveSpeed
            var speedValue = flips ? threat(from: target, to: source) * 0.5 : 3
            if status == .bind {
                speedValue += BattleEngine.bestDamage(from: source, to: target) * (1 / BattleRules.bindDefense - 1) * (turns - 1)
            }
            value = speedValue
        }
        return value * lifetime
    }
}
