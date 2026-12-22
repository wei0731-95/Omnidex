import Foundation
import SwiftData

// MARK: - 每日任務

@Model
final class Quest {
    var dateKey: String
    var slot: Int
    var kindRaw: String
    var elementRaw: String?
    var materialRaw: String?
    var target: Int
    var progress: Int
    var rewardExp: Int
    var isClaimed: Bool

    init(dateKey: String, slot: Int, spec: QuestSpec) {
        self.dateKey = dateKey
        self.slot = slot
        self.kindRaw = spec.kind.rawValue
        self.elementRaw = spec.element?.rawValue
        self.materialRaw = spec.material?.rawValue
        self.target = spec.target
        self.progress = 0
        self.rewardExp = spec.rewardExp
        self.isClaimed = false
    }

    var spec: QuestSpec {
        QuestSpec(
            kind: QuestKind(rawValue: kindRaw) ?? .captureCount,
            element: elementRaw.flatMap(Element.init(rawValue:)),
            material: materialRaw.flatMap(Material.init(rawValue:)),
            target: target,
            rewardExp: rewardExp
        )
    }

    var isCompleted: Bool { progress >= target }
}

// MARK: - 戰報

@Model
final class BattleLog {
    var date: Date
    var opponentName: String
    var opponentKindRaw: String
    var opponentUID: String?
    var didWin: Bool
    /// 我方擊倒數、對方擊倒數
    var myKOs: Int
    var theirKOs: Int
    var expGained: Int
    var narrative: String
    var myTeamNames: [String]
    var theirTeamNames: [String]
    var seed: Int
    /// true：好友來挑戰我的防守隊伍（從 Firebase 動態同步）
    var isDefense: Bool
    var isDemo: Bool = false

    init(
        date: Date = .now,
        opponentName: String,
        opponentKind: OpponentKind,
        opponentUID: String?,
        didWin: Bool,
        myKOs: Int,
        theirKOs: Int,
        expGained: Int,
        narrative: String,
        myTeamNames: [String],
        theirTeamNames: [String],
        seed: Int,
        isDefense: Bool = false
    ) {
        self.date = date
        self.opponentName = opponentName
        self.opponentKindRaw = opponentKind.rawValue
        self.opponentUID = opponentUID
        self.didWin = didWin
        self.myKOs = myKOs
        self.theirKOs = theirKOs
        self.expGained = expGained
        self.narrative = narrative
        self.myTeamNames = myTeamNames
        self.theirTeamNames = theirTeamNames
        self.seed = seed
        self.isDefense = isDefense
    }

    var opponentKind: OpponentKind { OpponentKind(rawValue: opponentKindRaw) ?? .npc }
}

enum OpponentKind: String, Codable, Sendable {
    case friend, npc, doctor
}

// MARK: - 好友（Firestore 的本機快取）

@Model
final class Friend {
    var uid: String
    var name: String
    var friendCode: String
    var level: Int
    var teamPower: Int
    var wins: Int
    var addedAt: Date

    init(uid: String, name: String, friendCode: String, level: Int, teamPower: Int, wins: Int, addedAt: Date = .now) {
        self.uid = uid
        self.name = name
        self.friendCode = friendCode
        self.level = level
        self.teamPower = teamPower
        self.wins = wins
        self.addedAt = addedAt
    }
}

// MARK: - 可序列化的物靈快照（Firestore、NPC、對戰共用）

struct MonsterSnapshot: Codable, Sendable, Hashable, Identifiable {
    var id: String
    var dexNumber: Int
    var name: String
    var species: String
    var dexDescription: String
    var sourceLabel: String
    var sourceName: String
    var materialRaw: String
    var elementRaw: String
    var rarityRaw: String
    var rarityScore: Int
    var isShiny: Bool
    var hp: Int
    var attack: Int
    var defense: Int
    var speed: Int
    var skills: [Skill]
    var level: Int
    var exp: Int
    var evolutionStage: Int
    var capturedAt: Date
    var placeName: String?
    var weatherRaw: String?
    var artAssetName: String?
    /// 縮圖（JPEG base64），給好友圖鑑與對戰顯示
    var thumbnail: String?

    var material: Material { Material(rawValue: materialRaw) ?? .plastic }
    var element: Element { Element(rawValue: elementRaw) ?? .wind }
    var rarity: Rarity { Rarity(rawValue: rarityRaw) ?? .common }
    var stats: MonsterStats { MonsterStats(hp: hp, attack: attack, defense: defense, speed: speed) }
    var thumbnailData: Data? { thumbnail.flatMap { Data(base64Encoded: $0) } }
    var power: Int { Progression.power(stats: stats, level: level) }
}
