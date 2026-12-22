import Foundation

enum QuestKind: String, Codable, CaseIterable, Sendable {
    case captureElement, captureCombo, captureNight, captureNewPlace, captureCount, captureRare
    case winBattle, winFriendBattle, superEffective, evolve

    var symbol: String {
        switch self {
        case .captureElement, .captureCombo: "sparkle.magnifyingglass"
        case .captureNight: "moon.stars.fill"
        case .captureNewPlace: "map.fill"
        case .captureCount: "camera.fill"
        case .captureRare: "diamond.fill"
        case .winBattle, .winFriendBattle: "bolt.fill"
        case .superEffective: "burst.fill"
        case .evolve: "arrow.up.forward.circle.fill"
        }
    }
}

struct QuestSpec: Equatable, Sendable {
    var kind: QuestKind
    var element: Element?
    var material: Material?
    var target: Int
    var rewardExp: Int

    var title: String {
        switch kind {
        case .captureElement:
            String(localized: "捕捉一隻\(element?.name ?? "")屬性的物靈")
        case .captureCombo:
            String(localized: "找一隻\(element?.name ?? "")屬性的\(material?.name ?? "")物靈")
        case .captureNight:
            String(localized: "晚上 10 點後捕捉一次")
        case .captureNewPlace:
            String(localized: "在新地點捕捉一隻物靈")
        case .captureCount:
            String(localized: "今天捕捉 \(target) 隻物靈")
        case .captureRare:
            String(localized: "捕捉一隻稀有以上的物靈")
        case .winBattle:
            String(localized: "贏得一場對戰")
        case .winFriendBattle:
            String(localized: "贏得一場好友對戰")
        case .superEffective:
            String(localized: "打出 \(target) 次「效果絕佳」")
        case .evolve:
            String(localized: "讓一隻物靈進化")
        }
    }

    /// 任務圖示的顏色依元素或類型決定
    var symbol: String {
        if let element, kind == .captureElement || kind == .captureCombo { return element.symbol }
        return kind.symbol
    }
}

/// 任務進度事件
enum QuestEvent: Sendable {
    case captured(element: Element, material: Material, rarity: Rarity, isNight: Bool, isNewPlace: Bool)
    case battleWon(vsFriend: Bool)
    case superEffectiveHits(Int)
    case evolved
}

enum QuestEngine {

    /// 每天固定的 3 個任務：一個捕捉類、一個情境類、一個對戰類。同一天、同一人結果固定。
    static func dailySpecs(dateKey: String, salt: String = "", hasFriends: Bool) -> [QuestSpec] {
        var rng = SeededGenerator(seed: StableHash.of(dateKey + salt))
        let element = Element.allCases.randomElement(using: &rng) ?? .fire
        let material = Material.allCases.randomElement(using: &rng) ?? .metal

        let capture: QuestSpec = Bool.random(using: &rng)
            ? QuestSpec(kind: .captureCombo, element: element, material: material, target: 1, rewardExp: 120)
            : QuestSpec(kind: .captureElement, element: element, target: 1, rewardExp: 80)

        let contextPool: [QuestSpec] = [
            QuestSpec(kind: .captureNight, target: 1, rewardExp: 80),
            QuestSpec(kind: .captureNewPlace, target: 1, rewardExp: 90),
            QuestSpec(kind: .captureCount, target: 3, rewardExp: 100),
            QuestSpec(kind: .captureRare, target: 1, rewardExp: 110),
        ]
        let context = contextPool.randomElement(using: &rng) ?? contextPool[0]

        var battlePool: [QuestSpec] = [
            QuestSpec(kind: .winBattle, target: 1, rewardExp: 100),
            QuestSpec(kind: .superEffective, target: 3, rewardExp: 110),
        ]
        if hasFriends { battlePool.append(QuestSpec(kind: .winFriendBattle, target: 1, rewardExp: 150)) }
        let battle = battlePool.randomElement(using: &rng) ?? battlePool[0]

        return [capture, context, battle]
    }

    /// 某個事件讓任務前進幾格
    static func increment(for spec: QuestSpec, event: QuestEvent) -> Int {
        switch (spec.kind, event) {
        case (.captureElement, .captured(let element, _, _, _, _)):
            return element == spec.element ? 1 : 0
        case (.captureCombo, .captured(let element, let material, _, _, _)):
            return element == spec.element && material == spec.material ? 1 : 0
        case (.captureNight, .captured(_, _, _, let isNight, _)):
            return isNight ? 1 : 0
        case (.captureNewPlace, .captured(_, _, _, _, let isNewPlace)):
            return isNewPlace ? 1 : 0
        case (.captureCount, .captured):
            return 1
        case (.captureRare, .captured(_, _, let rarity, _, _)):
            return rarity >= .rare ? 1 : 0
        case (.winBattle, .battleWon):
            return 1
        case (.winFriendBattle, .battleWon(let vsFriend)):
            return vsFriend ? 1 : 0
        case (.superEffective, .superEffectiveHits(let count)):
            return count
        case (.evolve, .evolved):
            return 1
        default:
            return 0
        }
    }
}
