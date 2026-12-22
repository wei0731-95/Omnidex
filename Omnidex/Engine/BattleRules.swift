import Foundation

// MARK: - 行動與招式

/// 這回合要做的事
enum BattleAction: Hashable, Sendable {
    /// 用第 i 個技能（0 屬性技、1 材質技、2 回復）
    case skill(Int)
    /// 能量集滿後的必殺技
    case ultimate
    /// 換上隊伍裡第 i 隻（3 對 3 才有）
    case switchTo(Int)
}

/// 招式種類。全部由現有的技能資料推導，存檔格式不用改。
enum MoveKind: Hashable, Sendable {
    /// 有屬性的攻擊：附帶元素效果
    case elemental(Element)
    /// 無屬性的材質技：效果由物靈的材質決定
    case technique(Material)
    /// 回復技：回血並解除異常
    case recover
    /// 必殺技
    case ultimate(Element)

    var isAttack: Bool {
        switch self {
        case .recover: false
        case .technique(let material): material != .electronic
        default: true
        }
    }
}

/// 一招的完整資訊（名稱給畫面顯示，種類決定規則與特效）
struct MoveInfo: Hashable, Sendable {
    var name: String
    var kind: MoveKind
    /// nil 代表必殺技
    var skillIndex: Int?
}

// MARK: - 異常狀態

enum StatusKind: String, CaseIterable, Hashable, Sendable {
    /// 灼傷：每回合扣血
    case burn
    /// 濕透：速度下降
    case soaked
    /// 麻痺：有機率無法行動
    case paralysis
    /// 恐懼：攻擊下降
    case fear
    /// 纏繞：速度大幅下降、防禦下降
    case bind
    /// 寄生：每回合被對手吸血
    case leech
}

struct StatusEffect: Hashable, Sendable {
    var kind: StatusKind
    var turns: Int
}

enum HealCause: Hashable, Sendable {
    case skill, drain, holy, leech
}

enum SelfDamageCause: Hashable, Sendable {
    case recoil, reflect, burn, leech
}

// MARK: - 數值

/// 戰鬥規則的所有數字集中在這裡，方便平衡。
enum BattleRules {
    static let maxEnergy = 100
    static let energyPerAction = 20
    static let energyWhenHit = 15
    /// 被剋或打中弱點時額外多拿的能量（落後的一方比較快放必殺，有翻盤機會）
    static let energyWhenHitHard = 10
    static let energyFromCharge = 10

    static let statusChance = 0.3
    static let baseCrit = 0.06
    /// 速度比對手快時，會心率最多再加多少
    static let speedCritBonus = 0.06
    static let critMultiplier = 1.5

    static let ultimatePower = 110.0
    /// 必殺技無視對手多少比例的防禦
    static let ultimatePierce = 0.25

    static let windPowerFactor = 0.85
    static let holyHealRatio = 0.25

    static let guardReduction = 0.4
    static let guardReflect = 0.25
    static let guardStrikeFactor = 0.35
    /// 連續架盾的成功率
    static let guardRepeatChance = 0.33
    static let bindStrikeFactor = 1.0
    static let multiHitFactor = 0.48
    static let multiHitRange = 2...4
    static let glassStrikeFactor = 1.4
    static let glassCrit = 0.6
    static let glassRecoil = 0.08
    static let drainStrikeFactor = 1.0
    static let drainRatio = 0.6
    static let leechStrikeFactor = 0.5
    static let leechRatio = 0.07
    static let burnRatio = 0.06
    static let paralysisSkip = 0.25
    static let soakedSpeed = 0.7
    static let bindSpeed = 0.5
    static let bindDefense = 0.75
    /// 纏繞：自己比對手快時的會心率（布織的速度優勢）
    static let bindFastCrit = 0.5
    static let fearAttack = 0.75
    static let chargeMultiplier = 1.7
    /// 回彈：上次出手後受到的傷害佔最大 HP 的比例 × 這個數，最多讓威力翻倍
    static let reboundScale = 2.0

    static func duration(_ kind: StatusKind) -> Int {
        kind == .paralysis ? 2 : 3
    }

    /// 屬性技（和必殺技）附帶的異常
    static func inflicts(_ element: Element) -> StatusKind? {
        switch element {
        case .fire: .burn
        case .water: .soaked
        case .thunder: .paralysis
        case .dark: .fear
        case .wind, .light: nil
        }
    }

    static func kind(of skill: Skill, owner: Combatant) -> MoveKind {
        kind(of: skill, material: owner.material)
    }

    static func kind(of skill: Skill, material: Material) -> MoveKind {
        if skill.isHealing { return .recover }
        if let element = skill.element { return .elemental(element) }
        return .technique(material)
    }

    static func ultimateName(for combatant: Combatant) -> String {
        let base = combatant.skills.first(where: { !$0.isHealing })?.name ?? combatant.element.name
        return String(localized: "\(base)・極")
    }

    static func move(_ action: BattleAction, for combatant: Combatant) -> MoveInfo? {
        switch action {
        case .skill(let index):
            guard let skill = combatant.skills[safe: index] else { return nil }
            return MoveInfo(name: skill.name, kind: kind(of: skill, owner: combatant), skillIndex: index)
        case .ultimate:
            return MoveInfo(name: ultimateName(for: combatant), kind: .ultimate(combatant.element), skillIndex: nil)
        case .switchTo:
            return nil
        }
    }

    /// 先制招：鐵壁、疾風
    static func isPriority(_ kind: MoveKind) -> Bool {
        kind == .technique(.metal) || kind == .elemental(.wind)
    }
}

// MARK: - 戰鬥中的狀態

extension Combatant {
    func has(_ kind: StatusKind) -> Bool {
        statuses.contains { $0.kind == kind }
    }

    var isUltimateReady: Bool { energy >= BattleRules.maxEnergy }

    var effectiveSpeed: Double {
        var value = Double(speed)
        if has(.soaked) { value *= BattleRules.soakedSpeed }
        if has(.bind) { value *= BattleRules.bindSpeed }
        return value
    }

    var effectiveAttack: Double {
        Double(attack) * (has(.fear) ? BattleRules.fearAttack : 1)
    }

    var effectiveDefense: Double {
        Double(max(1, defense)) * (has(.bind) ? BattleRules.bindDefense : 1)
    }

    /// 換下場時清掉的東西（換人也是解除異常的手段）
    mutating func clearVolatile() {
        statuses = []
        charged = false
        guarding = false
        usedGuard = false
        guardedLastTurn = false
        damageSinceAction = 0
    }
}

extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}
