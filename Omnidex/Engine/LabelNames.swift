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
        // 以下照 Vision 的標籤表補齊
        "tableware": "餐具", "utensil": "廚具", "cookware": "鍋具", "housewares": "家用品", "office_supplies": "文具", "clothing": "衣服", "footwear": "鞋子",
        "headgear": "帽子",
        "consumer_electronics": "電子產品", "appliance": "家電", "tool": "工具", "machine": "機器", "decoration": "擺飾", "jewelry": "飾品", "musical_instrument": "樂器",
        "shoes": "鞋子", "loafer": "皮鞋", "high_heel": "高跟鞋", "beanie": "毛帽", "baseball_hat": "棒球帽", "sunhat": "遮陽帽", "jeans": "牛仔褲",
        "hoodie": "帽T",
        "necktie": "領帶", "suitcase": "行李箱", "luggage": "行李箱", "briefcase": "公事包", "purse": "手提包", "wallet": "皮夾", "stuffed_animals": "布偶",
        "curtain": "窗簾", "sofa": "沙發", "mask": "面具", "mitten": "手套",
        "pan": "平底鍋", "pot_cooking": "鍋子", "ladle": "湯勺", "spatula": "鍋鏟", "whisk": "打蛋器", "corkscrew": "開瓶器", "grater": "刨絲器",
        "thermos": "保溫瓶", "hammer": "榔頭", "screwdriver": "螺絲起子", "pliers": "鉗子", "toolbox": "工具箱",
        "bell": "鈴鐺", "medal": "獎牌", "lighter": "打火機", "measuring_tape": "捲尺", "weight_scale": "體重計", "bathroom_faucet": "水龍頭", "kitchen_faucet": "水龍頭",
        "drinking_glass": "玻璃杯", "sunglasses": "太陽眼鏡", "goggles": "護目鏡", "wine_bottle": "酒瓶", "light_bulb": "燈泡", "hourglass": "沙漏", "piggybank": "存錢筒",
        "washbasin": "洗手台", "binoculars": "望遠鏡", "microscope": "顯微鏡",
        "stool": "凳子", "bench": "長椅", "folding_chair": "折疊椅", "swivel_chair": "辦公椅", "armchair": "扶手椅", "bookshelf": "書櫃", "cabinet": "櫃子",
        "newspaper": "報紙", "paper_bag": "紙袋", "carton": "紙盒", "calendar": "月曆", "sticky_note": "便利貼", "receipt": "發票", "ticket": "票券",
        "play_card": "撲克牌", "chess": "西洋棋", "jigsaw": "拼圖", "puzzles": "拼圖", "origami": "摺紙", "piano": "鋼琴", "ukulele": "烏克麗麗",
        "drum": "鼓", "broom": "掃把", "clothespin": "曬衣夾", "easel": "畫架", "cutting_board": "砧板", "paintbrush": "畫筆",
        "trash_can": "垃圾桶", "watering_can": "澆水壺", "straw_drinking": "吸管", "helmet": "安全帽", "dice": "骰子", "ball": "球", "basketball": "籃球",
        "baseball": "棒球", "soccer": "足球", "balloon": "氣球", "blocks": "積木", "doll": "娃娃", "figurine": "公仔", "credit_card": "信用卡",
        "mop": "拖把", "pacifier": "奶嘴", "cd": "光碟", "cassette": "錄音帶", "skateboard": "滑板",
        "computer_monitor": "螢幕", "gamepad": "遊戲手把", "joystick": "搖桿", "calculator": "計算機", "microphone": "麥克風", "printer": "印表機", "speakers_music": "喇叭",
        "electric_fan": "電風扇", "flashlight": "手電筒", "microwave": "微波爐", "toaster": "烤麵包機", "blender": "果汁機", "refrigerator": "冰箱", "vacuum": "吸塵器",
        "laundry_machine": "洗衣機", "stopwatch": "碼錶", "circuit_board": "電路板",
        "bouquet": "花束", "rose": "玫瑰", "sunflower": "向日葵", "tulip": "鬱金香", "orchid": "蘭花", "daisy": "雛菊", "bonsai": "盆景",
        "ferns": "蕨類", "decorative_plant": "盆栽", "foliage": "葉子",
        "donut": "甜甜圈", "cookie": "餅乾", "croissant": "可頌", "bagel": "貝果", "muffin": "馬芬", "cupcake": "杯子蛋糕", "waffle": "鬆餅",
        "pancake": "鬆餅", "hamburger": "漢堡", "fries": "薯條", "hotdog": "熱狗", "gyoza": "煎餃", "ramen": "拉麵", "sushi": "壽司",
        "spaghetti": "義大利麵", "curry": "咖哩", "salad": "沙拉", "popcorn": "爆米花", "pudding": "布丁", "ice_cream": "冰淇淋", "lollipop": "棒棒糖",
        "tea_drink": "茶", "juice": "果汁", "beer": "啤酒", "soda": "汽水", "fried_egg": "荷包蛋", "oranges": "橘子", "lemon": "檸檬",
        "grape": "葡萄", "strawberry": "草莓", "watermelon": "西瓜", "mango": "芒果", "pineapple": "鳳梨", "guava": "芭樂", "peach": "桃子",
        "pear": "梨子", "tomato": "番茄", "potato": "馬鈴薯", "carrot": "紅蘿蔔", "corn": "玉米", "onion": "洋蔥", "pumpkin": "南瓜",
        "broccoli": "花椰菜", "mushroom": "香菇", "avocado": "酪梨", "eggplant": "茄子", "papaya": "木瓜",
        "cat": "貓", "adult_cat": "貓", "kitten": "小貓", "dog": "狗", "candlestick": "燭台", "tent": "帳篷", "surfboard": "衝浪板",
        "seashell": "貝殼",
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
        // 以下照 Vision 的標籤表補齊
        "tableware": "食器", "utensil": "調理道具", "cookware": "鍋", "housewares": "生活用品", "office_supplies": "文房具", "clothing": "服", "footwear": "靴",
        "headgear": "帽子",
        "consumer_electronics": "電子機器", "appliance": "家電", "tool": "工具", "machine": "機械", "decoration": "置物", "jewelry": "アクセサリー", "musical_instrument": "楽器",
        "shoes": "靴", "sandal": "サンダル", "sock": "靴下", "boot": "ブーツ", "scarf": "マフラー", "glove": "手袋", "jacket": "ジャケット",
        "beanie": "ニット帽", "baseball_hat": "キャップ", "jeans": "ジーンズ", "suitcase": "スーツケース", "purse": "ハンドバッグ", "wallet": "財布", "stuffed_animals": "ぬいぐるみ",
        "sofa": "ソファ",
        "knife": "ナイフ", "coin": "コイン", "kettle": "やかん", "pan": "フライパン", "pot_cooking": "鍋", "ladle": "おたま", "spatula": "フライ返し",
        "whisk": "泡立て器", "thermos": "水筒", "hammer": "ハンマー", "screwdriver": "ドライバー", "pliers": "ペンチ", "bicycle": "自転車", "bell": "ベル",
        "medal": "メダル", "trophy": "トロフィー",
        "drinking_glass": "グラス", "vase": "花瓶", "jar": "びん", "teapot": "ティーポット", "sunglasses": "サングラス", "light_bulb": "電球", "hourglass": "砂時計",
        "piggybank": "貯金箱", "wine_bottle": "ワインボトル",
        "chair": "椅子", "table": "テーブル", "desk": "机", "stool": "スツール", "newspaper": "新聞", "magazine": "雑誌", "envelope": "封筒",
        "cardboard_box": "段ボール箱", "paper_bag": "紙袋", "calendar": "カレンダー", "sticky_note": "ふせん", "receipt": "レシート", "play_card": "トランプ", "jigsaw": "パズル",
        "puzzles": "パズル", "origami": "折り紙", "piano": "ピアノ", "ukulele": "ウクレレ", "violin": "バイオリン", "drum": "ドラム", "broom": "ほうき",
        "cutting_board": "まな板", "paintbrush": "絵筆",
        "trash_can": "ゴミ箱", "watering_can": "じょうろ", "bucket": "バケツ", "straw_drinking": "ストロー", "helmet": "ヘルメット", "dice": "サイコロ", "ball": "ボール",
        "basketball": "バスケットボール", "baseball": "野球ボール", "soccer": "サッカーボール", "balloon": "風船", "blocks": "積み木", "doll": "人形", "figurine": "フィギュア",
        "credit_card": "クレジットカード", "mop": "モップ", "toy": "おもちゃ", "candle": "ろうそく", "skateboard": "スケートボード",
        "computer": "パソコン", "computer_monitor": "モニター", "television": "テレビ", "gamepad": "ゲームパッド", "calculator": "電卓", "microphone": "マイク", "printer": "プリンター",
        "speakers_music": "スピーカー", "electric_fan": "扇風機", "flashlight": "懐中電灯", "microwave": "電子レンジ", "toaster": "トースター", "refrigerator": "冷蔵庫", "vacuum": "掃除機",
        "clock": "時計",
        "bouquet": "花束", "rose": "バラ", "sunflower": "ひまわり", "tulip": "チューリップ", "orchid": "ラン", "bonsai": "盆栽", "cactus": "サボテン",
        "decorative_plant": "鉢植え", "tree": "木", "foliage": "葉", "grass": "草",
        "food": "食べ物", "fruit": "果物", "apple": "りんご", "banana": "バナナ", "oranges": "みかん", "lemon": "レモン", "grape": "ぶどう",
        "strawberry": "いちご", "watermelon": "スイカ", "mango": "マンゴー", "pineapple": "パイナップル", "tomato": "トマト", "potato": "じゃがいも", "carrot": "にんじん",
        "corn": "とうもろこし", "onion": "玉ねぎ", "pumpkin": "かぼちゃ", "mushroom": "きのこ", "egg": "卵", "fried_egg": "目玉焼き",
        "donut": "ドーナツ", "cookie": "クッキー", "croissant": "クロワッサン", "cupcake": "カップケーキ", "pancake": "パンケーキ", "waffle": "ワッフル", "hamburger": "ハンバーガー",
        "sandwich": "サンドイッチ", "fries": "フライドポテト", "pizza": "ピザ", "gyoza": "餃子", "ramen": "ラーメン", "sushi": "寿司", "spaghetti": "スパゲッティ",
        "curry": "カレー", "salad": "サラダ", "soup": "スープ", "pudding": "プリン", "ice_cream": "アイスクリーム", "candy": "キャンディ", "chocolate": "チョコレート",
        "bubble_tea": "タピオカミルクティー", "tea_drink": "お茶", "juice": "ジュース",
        "cat": "猫", "adult_cat": "猫", "kitten": "子猫", "dog": "犬",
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
