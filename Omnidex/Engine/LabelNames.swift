import Foundation

/// Vision 標籤（英文 identifier）→ 顯示名稱。AI 可用時會另外產生名稱，這裡是備案。
enum LabelNames {
    /// 辨識模型無法使用時的替代標籤
    static let mysteryObject = "mystery_object"

    /// 給繪圖模型看的英文名稱；認不出來的回傳 nil
    static func promptName(_ label: String) -> String? {
        label == mysteryObject || label.isEmpty ? nil : label.replacingOccurrences(of: "_", with: " ")
    }

    private static let zh: [String: String] = [
        "mystery_object": "神秘物品",
        "slipper": "拖鞋", "shoe": "鞋子", "sneaker": "球鞋", "sandal": "涼鞋", "sock": "襪子", "boot": "靴子",
        "hat": "帽子", "cap": "鴨舌帽", "towel": "毛巾", "bag": "包包", "backpack": "背包", "pillow": "枕頭",
        "blanket": "毯子", "teddy_bear": "泰迪熊", "jacket": "外套", "scarf": "圍巾", "glove": "手套", "shirt": "襯衫",
        "scissors": "剪刀", "key": "鑰匙", "spoon": "湯匙", "fork": "叉子", "knife": "刀子", "coin": "硬幣",
        "cooking_pot": "鍋子", "frying_pan": "平底鍋", "kettle": "水壺", "wrench": "扳手", "bicycle": "腳踏車",
        "lock": "鎖", "faucet": "水龍頭", "tin_can": "罐頭",
        "cup": "杯子", "mug": "馬克杯", "glass": "玻璃杯", "bowl": "碗", "plate": "盤子", "vase": "花瓶",
        "jar": "罐子", "eyeglasses": "眼鏡", "mirror": "鏡子", "teapot": "茶壺",
        "book": "書", "paper": "紙", "notebook": "筆記本", "chopsticks": "筷子", "pencil": "鉛筆", "box": "盒子",
        "cardboard_box": "紙箱", "chair": "椅子", "table": "桌子", "desk": "書桌", "envelope": "信封", "magazine": "雜誌",
        "bottle": "瓶子", "water_bottle": "寶特瓶", "card": "卡片", "toy": "玩具", "container": "容器", "bucket": "水桶",
        "straw": "吸管", "umbrella": "雨傘", "pen": "筆", "ruler": "尺", "tape": "膠帶",
        "phone": "手機", "cellphone": "手機", "computer": "電腦", "laptop": "筆電", "computer_keyboard": "鍵盤",
        "keyboard": "鍵盤", "computer_mouse": "滑鼠", "mouse": "滑鼠", "headphones": "耳機", "earphones": "耳機",
        "camera": "相機", "television": "電視", "monitor": "螢幕", "remote_control": "遙控器", "speaker": "喇叭",
        "watch": "手錶", "cable": "線材", "charger": "充電器", "game_controller": "遊戲手把", "tablet": "平板",
        "plant": "植物", "flower": "花", "tree": "樹", "leaf": "葉子", "grass": "草", "cactus": "仙人掌",
        "succulent": "多肉植物", "houseplant": "盆栽", "potted_plant": "盆栽",
        "food": "食物", "rice": "米飯", "bread": "麵包", "fruit": "水果", "apple": "蘋果", "banana": "香蕉",
        "noodles": "麵", "coffee": "咖啡", "tea": "茶", "cake": "蛋糕", "dessert": "甜點", "egg": "蛋",
        "sandwich": "三明治", "pizza": "披薩", "burger": "漢堡", "dumpling": "水餃", "soup": "湯", "candy": "糖果",
        "chocolate": "巧克力", "bubble_tea": "珍珠奶茶",
        "guitar": "吉他", "violin": "小提琴", "telescope": "望遠鏡", "trophy": "獎盃", "globe": "地球儀",
        "toothbrush": "牙刷", "clock": "時鐘", "lamp": "檯燈", "candle": "蠟燭",
    ]

    private static let ja: [String: String] = [
        "mystery_object": "なぞの物体",
        "slipper": "スリッパ", "shoe": "靴", "sneaker": "スニーカー", "hat": "帽子", "towel": "タオル",
        "bag": "かばん", "backpack": "リュック", "pillow": "枕", "scissors": "はさみ", "key": "鍵",
        "spoon": "スプーン", "fork": "フォーク", "cooking_pot": "鍋", "cup": "コップ", "mug": "マグカップ",
        "bowl": "お椀", "plate": "皿", "eyeglasses": "メガネ", "book": "本", "notebook": "ノート",
        "chopsticks": "箸", "pencil": "鉛筆", "box": "箱", "bottle": "ボトル", "umbrella": "傘", "pen": "ペン",
        "phone": "スマホ", "laptop": "ノートPC", "computer_keyboard": "キーボード", "computer_mouse": "マウス",
        "headphones": "ヘッドホン", "camera": "カメラ", "watch": "腕時計", "plant": "植物", "flower": "花",
        "houseplant": "鉢植え", "rice": "ご飯", "bread": "パン", "coffee": "コーヒー", "tea": "お茶",
        "cake": "ケーキ", "guitar": "ギター", "toothbrush": "歯ブラシ", "lamp": "ランプ",
    ]

    static func localized(_ label: String) -> String {
        let key = label.lowercased()
        let language = Locale.current.language.languageCode?.identifier ?? "zh"
        switch language {
        case "zh":
            if let name = zh[key] { return name }
        case "ja":
            if let name = ja[key] { return name }
        default:
            break
        }
        return key.replacingOccurrences(of: "_", with: " ")
    }
}
