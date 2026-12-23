import Foundation

/// 夥伴會說的話：依情境、好感度和材質挑一句
enum PartnerLines {
    enum Moment { case greet, pet, petFull, feed, idle, noCandy }

    static func pick(_ moment: Moment, name: String, material: Material, bond: Int, avoiding last: String? = nil) -> String {
        let pool = lines(moment, name: name, material: material, bond: bond)
        return pool.filter { $0 != last }.randomElement() ?? pool.first ?? ""
    }

    static func lines(_ moment: Moment, name: String, material: Material, bond: Int) -> [String] {
        switch moment {
        case .greet:
            var pool: [String]
            switch DayPhase.current() {
            case .morning: pool = [String(localized: "早安！今天要去哪裡探險？")]
            case .day: pool = [String(localized: "你來啦！我等你好久了。")]
            case .dusk: pool = [String(localized: "夕陽好漂亮，陪我看一下嘛。")]
            case .night: pool = [String(localized: "夜深了，星星都出來陪我們了。")]
            }
            pool.append(String(localized: "今天也請多多指教！"))
            pool.append(materialLine(material))
            if bond >= 3 { pool.append(String(localized: "看到你，今天就變成好日子了！")) }
            if bond >= 5 { pool.append(String(localized: "不管去哪裡，我都要跟你一起。")) }
            return pool
        case .pet:
            var pool = [
                String(localized: "嘿嘿，好癢喔！"),
                String(localized: "再摸一下，再一下就好。"),
                String(localized: "你的手好溫暖。"),
            ]
            if bond <= 1 { pool.append(String(localized: "咦？你、你在幹嘛啦！")) }
            if bond >= 4 { pool.append(String(localized: "這是我一天裡最喜歡的時候。")) }
            return pool
        case .petFull:
            return [
                String(localized: "今天已經超級滿足了！"),
                String(localized: "好感滿滿！明天再繼續吧。"),
            ]
        case .feed:
            return [
                String(localized: "好甜！力氣都湧上來了！"),
                String(localized: "嚼嚼嚼……還有嗎？"),
                String(localized: "這是我吃過最好吃的糖果！"),
            ]
        case .noCandy:
            return [String(localized: "糖果吃完了……去簽到或爬塔找一些吧！")]
        case .idle:
            return [
                materialLine(material),
                String(localized: "摸摸我，或給我一顆糖果好不好？"),
                String(localized: "下一場對戰，換我上場吧！"),
            ]
        }
    }

    private static func materialLine(_ material: Material) -> String {
        switch material {
        case .metal: String(localized: "鏘！你聽，我今天的聲音很清脆吧。")
        case .fabric: String(localized: "累了就靠過來，我很軟的。")
        case .paperWood: String(localized: "我身上有故事的味道，你聞聞看。")
        case .plastic: String(localized: "怎麼摔都不怕，我可是很耐用的！")
        case .glassCeramic: String(localized: "輕一點喔，我是玻璃心……開玩笑的！")
        case .food: String(localized: "看什麼看，我不能吃啦！")
        case .plant: String(localized: "今天的陽光喝起來甜甜的。")
        case .electronic: String(localized: "嗶嗶，電力百分之百，隨時可以出發！")
        }
    }
}
