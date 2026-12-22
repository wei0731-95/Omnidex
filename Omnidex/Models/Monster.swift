import Foundation
import SwiftData

/// 物靈可以切換的三種圖
enum ArtSource: String, CaseIterable, Identifiable, Sendable {
    /// 拍下來的照片（去背）
    case photo
    /// Image Playground 畫的，或內建素材
    case illustration
    /// 用自己的顯卡畫的
    case gpu

    var id: String { rawValue }
}

/// 一隻物靈。列舉以 rawValue 字串儲存，方便 SwiftData 查詢與日後資料遷移。
@Model
final class Monster {
    /// 跨裝置用的穩定 ID（Firestore 文件 ID）
    var monsterID: String = UUID().uuidString
    var dexNumber: Int
    var name: String
    var species: String
    var dexDescription: String

    /// Vision 辨識出的物品標籤，例如 "slipper"
    var sourceLabel: String
    /// 物品的在地化名稱，例如「拖鞋」
    var sourceName: String = ""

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

    // 養成
    var level: Int = 1
    var exp: Int = 0
    var evolutionStage: Int = 0

    // 圖片放外部檔案，避免資料庫肥大
    @Attribute(.externalStorage) var artImage: Data?
    @Attribute(.externalStorage) var cutoutImage: Data?
    @Attribute(.externalStorage) var photo: Data?
    /// 用自己的顯卡畫的插圖（去背 PNG）
    @Attribute(.externalStorage) var gpuArtImage: Data?
    /// 現在顯示哪一張（`ArtSource`）。nil 是沒選過，照預設順序
    var artSourceRaw: String?
    /// 內建素材（示範資料、NPC）的圖片名稱
    var artAssetName: String?

    // 捕獲情境
    var capturedAt: Date
    var latitude: Double?
    var longitude: Double?
    var placeName: String?
    var weatherRaw: String?

    // 其他狀態
    var receivedFrom: String?
    var isDemo: Bool = false

    init(
        dexNumber: Int,
        name: String,
        species: String,
        dexDescription: String,
        sourceLabel: String,
        sourceName: String,
        material: Material,
        element: Element,
        rarity: Rarity,
        rarityScore: Int,
        isShiny: Bool,
        stats: MonsterStats,
        skills: [Skill],
        artImage: Data?,
        cutoutImage: Data?,
        photo: Data?,
        capturedAt: Date,
        latitude: Double?,
        longitude: Double?,
        placeName: String? = nil,
        weather: WeatherKind? = nil
    ) {
        self.monsterID = UUID().uuidString
        self.dexNumber = dexNumber
        self.name = name
        self.species = species
        self.dexDescription = dexDescription
        self.sourceLabel = sourceLabel
        self.sourceName = sourceName
        self.materialRaw = material.rawValue
        self.elementRaw = element.rawValue
        self.rarityRaw = rarity.rawValue
        self.rarityScore = rarityScore
        self.isShiny = isShiny
        self.hp = stats.hp
        self.attack = stats.attack
        self.defense = stats.defense
        self.speed = stats.speed
        self.skills = skills
        self.artImage = artImage
        self.cutoutImage = cutoutImage
        self.photo = photo
        self.capturedAt = capturedAt
        self.latitude = latitude
        self.longitude = longitude
        self.placeName = placeName
        self.weatherRaw = weather?.rawValue
    }

    var material: Material {
        get { Material(rawValue: materialRaw) ?? .plastic }
        set { materialRaw = newValue.rawValue }
    }

    var element: Element {
        get { Element(rawValue: elementRaw) ?? .wind }
        set { elementRaw = newValue.rawValue }
    }

    var rarity: Rarity {
        get { Rarity(rawValue: rarityRaw) ?? .common }
        set { rarityRaw = newValue.rawValue }
    }

    var weather: WeatherKind? {
        weatherRaw.flatMap(WeatherKind.init(rawValue:))
    }

    var stats: MonsterStats {
        get { MonsterStats(hp: hp, attack: attack, defense: defense, speed: speed) }
        set {
            hp = newValue.hp
            attack = newValue.attack
            defense = newValue.defense
            speed = newValue.speed
        }
    }

    // MARK: 顯示哪一張圖

    func hasArt(_ source: ArtSource) -> Bool {
        switch source {
        case .photo: cutoutImage != nil || photo != nil
        case .illustration: artImage != nil || artAssetName != nil
        case .gpu: gpuArtImage != nil
        }
    }

    /// 選好的那張不見了（例如從雲端還原）就用預設：插圖 > 顯卡插圖 > 照片
    var artSource: ArtSource {
        get {
            if let chosen = artSourceRaw.flatMap(ArtSource.init(rawValue:)), hasArt(chosen) { return chosen }
            return hasArt(.illustration) ? .illustration : hasArt(.gpu) ? .gpu : .photo
        }
        set { artSourceRaw = newValue.rawValue }
    }

    /// 現在要顯示的圖。內建素材沒有 Data，看 `activeAssetName`。
    var activeImageData: Data? {
        switch artSource {
        case .photo: cutoutImage ?? photo
        case .illustration: artImage
        case .gpu: gpuArtImage
        }
    }

    var activeAssetName: String? {
        artSource == .illustration && artImage == nil ? artAssetName : nil
    }

    /// 戰力：四項能力值總和，依等級加權
    var power: Int { Progression.power(stats: stats, level: level) }

    var displaySourceName: String {
        sourceName.isEmpty ? LabelNames.localized(sourceLabel) : sourceName
    }

    var dexNumberText: String { String(format: "No.%03d", dexNumber) }
}

struct MonsterStats: Equatable, Sendable, Codable {
    var hp: Int
    var attack: Int
    var defense: Int
    var speed: Int

    var total: Int { hp + attack + defense + speed }
}
