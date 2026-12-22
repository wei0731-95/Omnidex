import Foundation
import SwiftData
import CoreLocation

/// 內建物靈：示範資料與 NPC 隊伍共用。
struct SpeciesTemplate: Sendable {
    var key: String
    var name: String
    var species: String
    var description: String
    var label: String
    var sourceName: String
    var material: Material
    var element: Element
    var rarity: Rarity
    var rarityScore: Int
    /// 在 `referenceLevel` 時的能力值（設計稿數值）
    var stats: MonsterStats
    var referenceLevel: Int
    var skills: [Skill]
    var assetName: String?

    /// Lv 1 的基礎能力值（從參考等級往回推）
    var baseStats: MonsterStats {
        let growth = Progression.grow(MonsterStats(hp: 0, attack: 0, defense: 0, speed: 0), material: material, levels: referenceLevel - 1)
        return MonsterStats(
            hp: max(10, stats.hp - growth.hp),
            attack: max(10, stats.attack - growth.attack),
            defense: max(10, stats.defense - growth.defense),
            speed: max(10, stats.speed - growth.speed)
        )
    }

    func stats(at level: Int) -> MonsterStats {
        Progression.grow(baseStats, material: material, levels: level - 1)
    }

    func snapshot(id: String, level: Int, dexNumber: Int = 0) -> MonsterSnapshot {
        let s = stats(at: level)
        return MonsterSnapshot(
            id: id, dexNumber: dexNumber, name: name, species: species, dexDescription: description,
            sourceLabel: label, sourceName: sourceName, materialRaw: material.rawValue, elementRaw: element.rawValue,
            rarityRaw: rarity.rawValue, rarityScore: rarityScore, isShiny: false,
            hp: s.hp, attack: s.attack, defense: s.defense, speed: s.speed, skills: skills,
            level: level, exp: 0, evolutionStage: 0, capturedAt: .now, placeName: nil, weatherRaw: nil,
            artAssetName: assetName, thumbnail: nil
        )
    }
}

enum GameContent {
    private static func skill(_ name: String, _ effect: String, _ element: Element?, _ power: Int) -> Skill {
        Skill(name: name, effect: effect, element: element, power: power, isHealing: false)
    }
    private static func heal(_ name: String, _ effect: String) -> Skill {
        Skill(name: name, effect: effect, element: nil, power: 0, isHealing: true)
    }

    // MARK: 示範物靈（有 Gemini 插圖）

    static var demoSpecies: [SpeciesTemplate] {[
        SpeciesTemplate(
            key: "slipper", name: String(localized: "啪嗒鞋靈"), species: String(localized: "拖鞋物靈"),
            description: String(localized: "被踩過三千次仍不放棄的室內鞋。深夜會自己走到門口，守護主人回家的路。"),
            label: "slipper", sourceName: String(localized: "拖鞋"), material: .fabric, element: .wind,
            rarity: .legendary, rarityScore: 84, stats: MonsterStats(hp: 82, attack: 54, defense: 40, speed: 96), referenceLevel: 12,
            skills: [skill(String(localized: "疾風拖行"), String(localized: "捲起旋風高速衝撞"), .wind, 60),
                     skill(String(localized: "啪嗒連擊"), String(localized: "鞋底連續拍打"), nil, 45),
                     heal(String(localized: "回家之路"), String(localized: "想起回家的路，恢復 HP"))],
            assetName: "demo_slipper"),
        SpeciesTemplate(
            key: "headphones", name: String(localized: "迴音蝠"), species: String(localized: "耳機物靈"),
            description: String(localized: "把耳罩當成翅膀的夜行物靈。聽得見三條街外的鬧鐘，總在主人睡著後偷偷把音量調小。"),
            label: "headphones", sourceName: String(localized: "耳機"), material: .electronic, element: .thunder,
            rarity: .epic, rarityScore: 68, stats: MonsterStats(hp: 70, attack: 88, defense: 62, speed: 75), referenceLevel: 14,
            skills: [skill(String(localized: "雷鳴音波"), String(localized: "放大音量化為雷擊"), .thunder, 70),
                     skill(String(localized: "重低音衝擊"), String(localized: "震動空氣撞向對手"), nil, 45),
                     heal(String(localized: "降噪結界"), String(localized: "隔絕雜音，恢復 HP"))],
            assetName: "demo_headphones"),
        SpeciesTemplate(
            key: "mug", name: String(localized: "瓷瓷咖"), species: String(localized: "馬克杯物靈"),
            description: String(localized: "每天早上被裝滿熱咖啡，於是學會了噴出蒸氣火焰。摔過一次留下金色裂痕，從此更加勇敢。"),
            label: "mug", sourceName: String(localized: "馬克杯"), material: .glassCeramic, element: .fire,
            rarity: .rare, rarityScore: 47, stats: MonsterStats(hp: 50, attack: 76, defense: 34, speed: 55), referenceLevel: 9,
            skills: [skill(String(localized: "熱拿鐵噴射"), String(localized: "噴出滾燙蒸氣"), .fire, 65),
                     skill(String(localized: "釉面反擊"), String(localized: "用光滑杯身撞擊"), nil, 50),
                     heal(String(localized: "續杯"), String(localized: "再來一杯，恢復 HP"))],
            assetName: "demo_mug"),
        SpeciesTemplate(
            key: "scissors", name: String(localized: "雙刃剪剪"), species: String(localized: "剪刀物靈"),
            description: String(localized: "總在抽屜深處等待的剪刀物靈。只在月光下開合雙刃，據說能剪斷惡夢的線。"),
            label: "scissors", sourceName: String(localized: "剪刀"), material: .metal, element: .dark,
            rarity: .rare, rarityScore: 52, stats: MonsterStats(hp: 55, attack: 50, defense: 76, speed: 44), referenceLevel: 10,
            skills: [skill(String(localized: "暗影裁斷"), String(localized: "從影子裡剪下一刀"), .dark, 65),
                     skill(String(localized: "鋼刃交叉"), String(localized: "雙刃交錯斬擊"), nil, 50),
                     heal(String(localized: "磨刃"), String(localized: "磨亮刀鋒，恢復 HP"))],
            assetName: "demo_scissors"),
        SpeciesTemplate(
            key: "luroufan", name: String(localized: "滷滷飯糰獸"), species: String(localized: "滷肉飯物靈"),
            description: String(localized: "由一碗滷肉飯喚醒，身上永遠冒著熱氣。滷汁會化成水珠漂在身邊，誰靠近都會肚子餓。"),
            label: "rice", sourceName: String(localized: "滷肉飯"), material: .food, element: .water,
            rarity: .common, rarityScore: 31, stats: MonsterStats(hp: 74, attack: 46, defense: 45, speed: 40), referenceLevel: 7,
            skills: [skill(String(localized: "滷汁漩渦"), String(localized: "捲起香濃滷汁"), .water, 55),
                     skill(String(localized: "飯粒連射"), String(localized: "發射熱騰騰的飯粒"), nil, 40),
                     heal(String(localized: "加顆滷蛋"), String(localized: "補充營養，恢復 HP"))],
            assetName: "demo_luroufan"),
        SpeciesTemplate(
            key: "sprout", name: String(localized: "綠芽仔"), species: String(localized: "盆栽物靈"),
            description: String(localized: "窗台上的小盆栽，白天努力曬太陽，把光收集在葉子裡。睡覺時會發出微微的金光。"),
            label: "houseplant", sourceName: String(localized: "盆栽"), material: .plant, element: .light,
            rarity: .common, rarityScore: 28, stats: MonsterStats(hp: 62, attack: 40, defense: 50, speed: 45), referenceLevel: 6,
            skills: [skill(String(localized: "晨光射線"), String(localized: "釋放收集的陽光"), .light, 55),
                     skill(String(localized: "葉片飛鏢"), String(localized: "射出銳利的葉子"), nil, 40),
                     heal(String(localized: "光合作用"), String(localized: "曬曬太陽，恢復 HP"))],
            assetName: "demo_sprout"),
        SpeciesTemplate(
            key: "umbrella", name: String(localized: "傘傘雨童"), species: String(localized: "雨傘物靈"),
            description: String(localized: "梅雨季的守護者。一撐開，雨滴就會繞著它跳舞；被遺忘在捷運上三次，都自己找到路回家。"),
            label: "umbrella", sourceName: String(localized: "雨傘"), material: .plastic, element: .water,
            rarity: .epic, rarityScore: 65, stats: MonsterStats(hp: 66, attack: 66, defense: 64, speed: 68), referenceLevel: 11,
            skills: [skill(String(localized: "驟雨迴旋"), String(localized: "旋轉傘面甩出暴雨"), .water, 70),
                     skill(String(localized: "傘骨突刺"), String(localized: "收傘直刺"), nil, 50),
                     heal(String(localized: "晴天娃娃"), String(localized: "祈求放晴，恢復 HP"))],
            assetName: "demo_umbrella"),
        SpeciesTemplate(
            key: "notebook", name: String(localized: "燼頁書靈"), species: String(localized: "筆記本物靈"),
            description: String(localized: "寫滿期末筆記的筆記本，熬夜的熱情化成紙頁邊緣的火光。翻頁時會飄出小小的火星。"),
            label: "notebook", sourceName: String(localized: "筆記本"), material: .paperWood, element: .fire,
            rarity: .rare, rarityScore: 44, stats: MonsterStats(hp: 44, attack: 70, defense: 38, speed: 52), referenceLevel: 8,
            skills: [skill(String(localized: "筆記燎原"), String(localized: "點燃滿頁重點"), .fire, 65),
                     skill(String(localized: "紙刃風暴"), String(localized: "撕下紙頁當飛刀"), nil, 50),
                     heal(String(localized: "重點整理"), String(localized: "整理思緒，恢復 HP"))],
            assetName: "demo_notebook"),
    ]}

    // MARK: NPC 專屬物靈

    static var npcSpecies: [SpeciesTemplate] {[
        SpeciesTemplate(
            key: "pot", name: String(localized: "不鏽鋼鍋靈"), species: String(localized: "鍋子物靈"),
            description: String(localized: "在廚房服役二十年的老鍋，身經百戰、刀槍不入，唯一害怕的是打雷。"),
            label: "cooking_pot", sourceName: String(localized: "鍋子"), material: .metal, element: .light,
            rarity: .rare, rarityScore: 50, stats: MonsterStats(hp: 66, attack: 48, defense: 84, speed: 36), referenceLevel: 12,
            skills: [skill(String(localized: "鍋蓋閃光"), String(localized: "反射刺眼光芒"), .light, 60),
                     skill(String(localized: "鐵壁鍋身"), String(localized: "用厚實鍋身撞擊"), nil, 45),
                     heal(String(localized: "小火慢燉"), String(localized: "慢慢恢復 HP"))],
            assetName: "spirit_pot"),
        SpeciesTemplate(
            key: "mouse", name: String(localized: "點點鼠"), species: String(localized: "滑鼠物靈"),
            description: String(localized: "連點速度快到冒火花的滑鼠物靈，最喜歡在對手眼前畫圈圈。"),
            label: "computer_mouse", sourceName: String(localized: "滑鼠"), material: .electronic, element: .thunder,
            rarity: .common, rarityScore: 34, stats: MonsterStats(hp: 50, attack: 70, defense: 46, speed: 74), referenceLevel: 12,
            skills: [skill(String(localized: "連點電擊"), String(localized: "高速點擊放電"), .thunder, 60),
                     skill(String(localized: "滾輪衝刺"), String(localized: "滾輪全速轉動"), nil, 45),
                     heal(String(localized: "重新開機"), String(localized: "恢復 HP"))],
            assetName: "spirit_mouse"),
        SpeciesTemplate(
            key: "bottle", name: String(localized: "寶特瓶仔"), species: String(localized: "寶特瓶物靈"),
            description: String(localized: "被好好回收過兩次的寶特瓶，對世界充滿感激，戰鬥時會噴出清涼的水柱。"),
            label: "water_bottle", sourceName: String(localized: "寶特瓶"), material: .plastic, element: .water,
            rarity: .common, rarityScore: 22, stats: MonsterStats(hp: 52, attack: 50, defense: 50, speed: 50), referenceLevel: 8,
            skills: [skill(String(localized: "清涼水柱"), String(localized: "噴出冰涼水柱"), .water, 55),
                     skill(String(localized: "瓶蓋彈射"), String(localized: "彈出瓶蓋攻擊"), nil, 40),
                     heal(String(localized: "回收再生"), String(localized: "恢復 HP"))],
            assetName: "spirit_bottle"),
        SpeciesTemplate(
            key: "towel", name: String(localized: "毛巾捲捲"), species: String(localized: "毛巾物靈"),
            description: String(localized: "曬過一百個大太陽的毛巾，蓬鬆到可以乘風飛行，甩動時會捲起小旋風。"),
            label: "towel", sourceName: String(localized: "毛巾"), material: .fabric, element: .wind,
            rarity: .common, rarityScore: 25, stats: MonsterStats(hp: 46, attack: 44, defense: 40, speed: 68), referenceLevel: 8,
            skills: [skill(String(localized: "旋風甩甩"), String(localized: "甩出小旋風"), .wind, 55),
                     skill(String(localized: "濕毛巾鞭"), String(localized: "沾濕後用力一抽"), nil, 45),
                     heal(String(localized: "曬太陽"), String(localized: "恢復 HP"))],
            assetName: "spirit_towel"),
        SpeciesTemplate(
            key: "bubbletea", name: String(localized: "珍奶啵啵"), species: String(localized: "珍珠奶茶物靈"),
            description: String(localized: "深夜才出沒的珍奶物靈，杯中的黑珍珠像一顆顆小月亮，會把人吸進甜甜的夢裡。"),
            label: "bubble_tea", sourceName: String(localized: "珍珠奶茶"), material: .food, element: .dark,
            rarity: .epic, rarityScore: 66, stats: MonsterStats(hp: 96, attack: 62, defense: 60, speed: 50), referenceLevel: 18,
            skills: [skill(String(localized: "黑珍珠月蝕"), String(localized: "射出漆黑珍珠"), .dark, 70),
                     skill(String(localized: "粗吸管衝擊"), String(localized: "用吸管猛戳"), nil, 50),
                     heal(String(localized: "全糖補給"), String(localized: "恢復 HP"))],
            assetName: "spirit_bubbletea"),
        SpeciesTemplate(
            key: "key", name: String(localized: "鑰匙騎士"), species: String(localized: "鑰匙物靈"),
            description: String(localized: "掛在包包上的鑰匙，每次碰撞都會擦出電光。自稱能打開任何一扇門。"),
            label: "key", sourceName: String(localized: "鑰匙"), material: .metal, element: .thunder,
            rarity: .rare, rarityScore: 55, stats: MonsterStats(hp: 72, attack: 70, defense: 92, speed: 50), referenceLevel: 18,
            skills: [skill(String(localized: "雷鎖突擊"), String(localized: "帶電鑰齒刺擊"), .thunder, 65),
                     skill(String(localized: "鑰匙圈連打"), String(localized: "甩動鑰匙圈"), nil, 50),
                     heal(String(localized: "上鎖防守"), String(localized: "恢復 HP"))],
            assetName: "spirit_key"),
        SpeciesTemplate(
            key: "telescope", name: String(localized: "星鏡學者"), species: String(localized: "望遠鏡物靈"),
            description: String(localized: "萬物博士的老夥伴，看過上萬顆星星。鏡片裡收藏著第一道星光，出手時整片天空都會亮起來。"),
            label: "telescope", sourceName: String(localized: "望遠鏡"), material: .glassCeramic, element: .light,
            rarity: .legendary, rarityScore: 92, stats: MonsterStats(hp: 96, attack: 120, defense: 70, speed: 88), referenceLevel: 25,
            skills: [skill(String(localized: "星光凝聚"), String(localized: "匯聚星光一擊"), .light, 80),
                     skill(String(localized: "鏡片折射"), String(localized: "折射光線攻擊"), nil, 55),
                     heal(String(localized: "觀星冥想"), String(localized: "恢復 HP"))],
            assetName: "spirit_telescope"),
        SpeciesTemplate(
            key: "pocketwatch", name: String(localized: "懷錶時守"), species: String(localized: "懷錶物靈"),
            description: String(localized: "博士隨身的懷錶，滴答聲能讓對手的時間慢半拍。錶面藏著雷電的齒輪。"),
            label: "watch", sourceName: String(localized: "懷錶"), material: .metal, element: .thunder,
            rarity: .epic, rarityScore: 74, stats: MonsterStats(hp: 96, attack: 86, defense: 118, speed: 66), referenceLevel: 25,
            skills: [skill(String(localized: "齒輪雷擊"), String(localized: "高速齒輪放電"), .thunder, 70),
                     skill(String(localized: "秒針刺擊"), String(localized: "精準的一刺"), nil, 55),
                     heal(String(localized: "時間倒轉"), String(localized: "恢復 HP"))],
            assetName: "spirit_pocketwatch"),
        SpeciesTemplate(
            key: "tome", name: String(localized: "典藏書魔"), species: String(localized: "古書物靈"),
            description: String(localized: "博士書房最深處的古書，記載著所有物靈的來歷。翻開它的人會聽見遠古的低語。"),
            label: "book", sourceName: String(localized: "古書"), material: .paperWood, element: .dark,
            rarity: .epic, rarityScore: 76, stats: MonsterStats(hp: 90, attack: 118, defense: 70, speed: 80), referenceLevel: 25,
            skills: [skill(String(localized: "禁頁低語"), String(localized: "讀出黑暗咒文"), .dark, 75),
                     skill(String(localized: "書頁風暴"), String(localized: "捲起千頁紙片"), nil, 55),
                     heal(String(localized: "知識補給"), String(localized: "恢復 HP"))],
            assetName: "spirit_tome"),
    ]}

    static func template(_ key: String) -> SpeciesTemplate? {
        (demoSpecies + npcSpecies).first { $0.key == key }
    }

    // MARK: NPC 訓練家

    struct NPCTrainer: Identifiable, Sendable {
        var id: String
        var name: String
        var initial: String
        var colorHex: UInt32
        var title: String
        var isDoctor: Bool
        var team: [MonsterSnapshot]

        var level: Int { team.map(\.level).max() ?? 1 }
        var teamPower: Int { team.reduce(0) { $0 + $1.power } }
        /// 頭像圖的素材名（npc-fish → npc_fish）。博士用自己的頭像元件，不走這裡。
        var avatarImage: String? { isDoctor ? nil : id.replacingOccurrences(of: "-", with: "_") }
    }

    static var npcTrainers: [NPCTrainer] {
        func team(_ id: String, _ entries: [(String, Int)]) -> [MonsterSnapshot] {
            entries.enumerated().compactMap { index, entry in
                template(entry.0)?.snapshot(id: "\(id)-\(index)", level: entry.1)
            }
        }
        return [
            NPCTrainer(id: "npc-fish", name: String(localized: "小魚"), initial: String(localized: "npc.initial.fish", defaultValue: "魚"), colorHex: 0x6FE0B0,
                       title: String(localized: "新手訓練家"), isDoctor: false,
                       team: team("npc-fish", [("bottle", 8), ("luroufan", 9), ("towel", 10)])),
            NPCTrainer(id: "npc-zhe", name: String(localized: "阿哲"), initial: String(localized: "npc.initial.zhe", defaultValue: "哲"), colorHex: 0x6FB8FF,
                       title: String(localized: "廚房研究家"), isDoctor: false,
                       team: team("npc-zhe", [("pot", 13), ("mouse", 14), ("mug", 15)])),
            NPCTrainer(id: "npc-qing", name: String(localized: "子晴"), initial: String(localized: "npc.initial.qing", defaultValue: "晴"), colorHex: 0xC59BFF,
                       title: String(localized: "夜行收藏家"), isDoctor: false,
                       team: team("npc-qing", [("bubbletea", 19), ("key", 20), ("umbrella", 21)])),
            NPCTrainer(id: "npc-doctor", name: String(localized: "萬物博士"), initial: String(localized: "npc.initial.doctor", defaultValue: "博"), colorHex: 0xF2B84B,
                       title: String(localized: "最終試煉"), isDoctor: true,
                       team: team("npc-doctor", [("pocketwatch", 25), ("tome", 25), ("telescope", 26)])),
        ]
    }

    // MARK: 示範資料

    /// 台北的幾個地點，給捕獲地圖展示
    private static let demoPlaces: [(String, Double, Double, Int, WeatherKind)] = [
        (String(localized: "宿舍 3F"), 25.0178, 121.5405, 22, .clear),
        (String(localized: "圖書館 2F"), 25.0174, 121.5363, 15, .cloudy),
        (String(localized: "系辦咖啡角"), 25.0192, 121.5421, 9, .clear),
        (String(localized: "工具間"), 25.0331, 121.5654, 23, .cloudy),
        (String(localized: "學餐"), 25.0151, 121.5389, 12, .rain),
        (String(localized: "窗台"), 25.0418, 121.5440, 12, .clear),
        (String(localized: "捷運公館站"), 25.0147, 121.5343, 18, .rain),
        (String(localized: "自習室"), 25.0263, 121.5277, 1, .clear),
    ]

    @MainActor
    static func loadDemo(into context: ModelContext, app: AppModel) {
        clearDemo(from: context, app: app)
        UserDefaults.standard.set(Bundle.main.preferredLocalizations.first ?? "zh-Hant", forKey: "demoLanguage")
        let existing = (try? context.fetch(FetchDescriptor<Monster>())) ?? []
        let startNumber = (existing.map(\.dexNumber).max() ?? 0) + 1
        let calendar = Calendar.current
        var created: [Monster] = []

        for (index, template) in demoSpecies.enumerated() {
            let place = demoPlaces[index % demoPlaces.count]
            let dayOffset = index % 7
            var date = calendar.date(byAdding: .day, value: -dayOffset, to: .now) ?? .now
            date = calendar.date(bySettingHour: place.3, minute: (index * 13) % 60, second: 0, of: date) ?? date
            if date > .now { date = calendar.date(byAdding: .hour, value: -1, to: .now) ?? .now }

            let monster = Monster(
                dexNumber: startNumber + index,
                name: template.name,
                species: template.species,
                dexDescription: template.description,
                sourceLabel: template.label,
                sourceName: template.sourceName,
                material: template.material,
                element: template.element,
                rarity: template.rarity,
                rarityScore: template.rarityScore,
                isShiny: template.key == "umbrella",
                stats: template.stats,
                skills: template.skills,
                artImage: nil,
                cutoutImage: nil,
                photo: nil,
                capturedAt: date,
                latitude: place.1,
                longitude: place.2,
                placeName: place.0,
                weather: place.4
            )
            monster.level = template.referenceLevel
            monster.exp = Progression.expToNext(level: template.referenceLevel) / 3
            monster.artAssetName = template.assetName
            monster.isDemo = true
            context.insert(monster)
            created.append(monster)
        }

        // 兩隻同類的綠芽仔，示範「可進化」
        for extra in 0..<2 {
            guard let template = demoSpecies.first(where: { $0.key == "sprout" }) else { break }
            let place = demoPlaces[5]
            let monster = Monster(
                dexNumber: startNumber + demoSpecies.count + extra,
                name: template.name, species: template.species, dexDescription: template.description,
                sourceLabel: template.label, sourceName: template.sourceName, material: template.material,
                element: template.element, rarity: .common, rarityScore: 24 + extra * 3, isShiny: false,
                stats: template.stats(at: 3 + extra), skills: template.skills, artImage: nil, cutoutImage: nil, photo: nil,
                capturedAt: calendar.date(byAdding: .day, value: -(extra + 1), to: .now) ?? .now,
                latitude: place.1 + 0.002 * Double(extra + 1), longitude: place.2 - 0.003, placeName: place.0, weather: .clear
            )
            monster.level = 3 + extra
            monster.artAssetName = template.assetName
            monster.isDemo = true
            context.insert(monster)
            created.append(monster)
        }

        // 戰報
        let logs = makeDemoLogs()
        for log in logs {
            log.isDemo = true
            context.insert(log)
        }
        try? context.save()

        let byKey = Dictionary(uniqueKeysWithValues: zip(demoSpecies.map(\.key), created.prefix(demoSpecies.count)))
        app.applyDemoProfile(
            partnerID: byKey["slipper"]?.monsterID,
            defense: [byKey["headphones"], byKey["slipper"], byKey["mug"]].compactMap { $0?.monsterID }
        )
        // 讓今天的任務有一個已完成
        if let quest = (try? context.fetch(FetchDescriptor<Quest>()))?.first(where: { $0.dateKey == Progression.dateKey(.now) && $0.slot == 1 }) {
            quest.progress = quest.target
        }
        try? context.save()
        app.afterDataChange(context)
    }

    private static func makeDemoLogs() -> [BattleLog] {
        [
            BattleLog(date: .now.addingTimeInterval(-3600 * 3), opponentName: String(localized: "阿哲"), opponentKind: .npc, opponentUID: nil,
                      didWin: true, myKOs: 3, theirKOs: 1, expGained: 150,
                      narrative: String(localized: "迴音蝠的雷鳴音波正中阿哲的不鏽鋼鍋靈，金屬怕雷，效果絕佳！你以 3 : 1 拿下這場對決。"),
                      myTeamNames: [String(localized: "迴音蝠"), String(localized: "啪嗒鞋靈"), String(localized: "瓷瓷咖")],
                      theirTeamNames: [String(localized: "不鏽鋼鍋靈"), String(localized: "點點鼠"), String(localized: "瓷瓷咖")], seed: 42),
            BattleLog(date: .now.addingTimeInterval(-86400), opponentName: String(localized: "子晴"), opponentKind: .npc, opponentUID: nil,
                      didWin: false, myKOs: 1, theirKOs: 3, expGained: 40,
                      narrative: String(localized: "子晴的珍奶啵啵在深夜氣場加持下連續兩次黑珍珠月蝕，你以 1 : 3 惜敗。下次記得帶光屬性！"),
                      myTeamNames: [String(localized: "迴音蝠"), String(localized: "啪嗒鞋靈"), String(localized: "瓷瓷咖")],
                      theirTeamNames: [String(localized: "珍奶啵啵"), String(localized: "鑰匙騎士"), String(localized: "傘傘雨童")], seed: 7),
        ]
    }

    /// App 語言換了：示範物靈的名字、描述、技能與示範戰報換成新語言。
    /// 只換文字，等級、進化、夥伴與隊伍都保留。
    @MainActor
    static func relocalizeDemoIfNeeded(in context: ModelContext) {
        let language = Bundle.main.preferredLocalizations.first ?? "zh-Hant"
        let defaults = UserDefaults.standard
        // 舊資料沒記錄語言時，當作是用開發語言（繁中）載入的
        let previous = defaults.string(forKey: "demoLanguage") ?? "zh-Hant"
        defaults.set(language, forKey: "demoLanguage")
        guard previous != language else { return }

        let monsters = (try? context.fetch(FetchDescriptor<Monster>(predicate: #Predicate { $0.isDemo }))) ?? []
        let templates = demoSpecies
        let places = demoPlaces
        for monster in monsters {
            guard let template = templates.first(where: { $0.assetName == monster.artAssetName }) else { continue }
            monster.species = template.species
            monster.sourceName = template.sourceName
            var names = template.skills.map { ($0.name, $0.effect) }
            if monster.evolutionStage == 0 {
                monster.name = template.name
                monster.dexDescription = template.description
            } else {
                let prefix = monster.evolutionStage == 1 ? String(localized: "超・") : String(localized: "極・")
                monster.name = prefix + template.name
                monster.dexDescription = String(localized: "吸收了同伴的力量，\(template.name)的\(template.element.name)屬性之力更加濃烈，連身形都變得更威風了。")
                if !names.isEmpty { names[0].0 = String(localized: "\(template.element.name)之怒") }
            }
            var skills = monster.skills
            for index in skills.indices where index < names.count {
                skills[index].name = names[index].0
                skills[index].effect = names[index].1
            }
            monster.skills = skills
            if let lat = monster.latitude,
               let place = places.min(by: { abs($0.1 - lat) < abs($1.1 - lat) }), abs(place.1 - lat) < 0.01 {
                monster.placeName = place.0
            }
        }

        let logs = (try? context.fetch(FetchDescriptor<BattleLog>(predicate: #Predicate { $0.isDemo }))) ?? []
        if !logs.isEmpty {
            logs.forEach(context.delete)
            for log in makeDemoLogs() {
                log.isDemo = true
                context.insert(log)
            }
        }
        try? context.save()
    }

    @MainActor
    static func clearDemo(from context: ModelContext, app: AppModel) {
        let monsters = (try? context.fetch(FetchDescriptor<Monster>(predicate: #Predicate { $0.isDemo }))) ?? []
        let logs = (try? context.fetch(FetchDescriptor<BattleLog>(predicate: #Predicate { $0.isDemo }))) ?? []
        guard !monsters.isEmpty || !logs.isEmpty else { return }
        // 舊版會在對戰、餵糖果、進化時把示範物靈傳上雲端，這裡順手清掉
        let ids = monsters.map(\.monsterID)
        Task { for id in ids { await app.cloud.deleteMonster(id: id) } }
        monsters.forEach(context.delete)
        logs.forEach(context.delete)
        try? context.save()
        app.revertDemoProfile()
        app.updateTrainer { trainer in ids.forEach { trainer.brawlRecords[$0] = nil } }
        app.afterDataChange(context)
    }
}
