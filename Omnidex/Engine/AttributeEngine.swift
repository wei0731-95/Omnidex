import Foundation

/// 標籤 → 材質、情境 → 元素。純規則，不碰 UI 也不碰 AI，方便寫單元測試。
enum AttributeEngine {

    /// Vision 常給出、但太籠統沒辦法變成物靈的標籤
    static let genericLabels: Set<String> = [
        "structure", "material", "object", "indoor", "outdoor", "people", "adult",
        "child", "room", "furniture", "textile", "wood_processed", "liquid", "art",
        "document", "screenshot", "blue_sky", "sky", "interior_room"
    ]

    /// 上位分類。Vision 會同時給「餐具」和「馬克杯」，而且籠統的那個信心通常比較高；
    /// 有更明確的標籤時就不用這些，真的只有這些才拿來用。
    static let broadLabels: Set<String> = [
        "tableware", "utensil", "housewares", "cookware", "container", "office_supplies", "decoration",
        "clothing", "footwear", "headgear", "jewelry", "timepiece", "cosmetic_tool", "optical_equipment",
        "consumer_electronics", "electronics", "computer", "appliance", "machine", "tool", "toy", "frame", "light",
        "musical_instrument", "string_instrument", "woodwind", "brass_music", "music",
        "plant", "decorative_plant", "vegetation", "foliage", "tree", "flower",
        "food", "drink", "fruit", "citrus_fruit", "berry", "vegetable", "meat", "seafood", "dessert", "baked_goods",
        "animal", "mammal", "canine", "feline", "bird", "insect", "vehicle", "conveyance", "engine_vehicle", "watercraft",
        "sport", "sports_equipment", "recreation", "games", "seat", "table",
        "kitchen", "kitchen_room", "kitchen_countertop", "bathroom", "bathroom_room", "bedroom", "living_room", "dining_room",
        "classroom", "domicile", "building", "printed_page", "illustrations", "handwriting", "textile", "land", "polka_dots",
    ]

    /// 每種材質的關鍵字，比對「整個單字」。
    /// 以前是比對片段：tableware 裡有 table 就變成紙木、clock 裡有 lock 就變成金屬。
    static let materialWords: [Material: Set<String>] = [
        .food: ["food", "rice", "bread", "fruit", "apple", "banana", "noodle", "drink", "coffee", "tea", "cake", "cupcake",
                "dessert", "meat", "vegetable", "snack", "egg", "sandwich", "pizza", "burger", "hamburger", "hotdog", "dumpling",
                "gyoza", "soup", "candy", "chocolate", "bagel", "donut", "cookie", "biscuit", "croissant", "muffin", "pastry", "pie",
                "pancake", "waffle", "toast", "sushi", "ramen", "spaghetti", "pasta", "curry", "salad", "fries", "popcorn", "pudding",
                "jelly", "juice", "beer", "wine", "cocktail", "milkshake", "smoothie", "soda", "cheese", "sausage", "bacon", "steak",
                "orange", "lemon", "lime", "grape", "strawberry", "blueberry", "watermelon", "melon", "mango", "papaya", "pineapple",
                "guava", "peach", "pear", "plum", "cherry", "kiwi", "avocado", "tomato", "potato", "carrot", "corn", "onion", "garlic",
                "pumpkin", "cucumber", "eggplant", "broccoli", "mushroom", "nut", "peanut", "cereal", "yogurt", "honey", "lollipop"],
        .plant: ["plant", "houseplant", "flower", "bouquet", "tree", "leaf", "leaves", "grass", "cactus", "succulent", "moss", "fern", "bonsai",
                 "foliage", "vegetation", "ivy", "bamboo", "rose", "tulip", "sunflower", "daisy", "orchid", "lily", "carnation", "wreath"],
        .electronic: ["phone", "cellphone", "smartphone", "payphone", "computer", "laptop", "keyboard", "keypad", "mouse", "headphone", "earphone",
                      "camera", "television", "monitor", "remote", "speaker", "watch", "cable", "charger", "electronic", "controller",
                      "gamepad", "joystick", "tablet", "printer", "projector", "microphone", "stereo", "tachometer", "calculator",
                      "appliance", "fan", "microwave", "toaster", "blender", "refrigerator", "dishwasher", "vacuum", "videogame", "drone",
                      "lamp", "bulb", "flashlight", "spotlight", "board", "thermostat", "clock"],
        .metal: ["scissors", "key", "spoon", "fork", "knife", "coin", "can", "tin", "pot", "pan", "cookware", "utensil", "wrench", "tool", "hammer",
                 "screwdriver", "plier", "bicycle", "metal", "kettle", "lock", "faucet", "medal", "trophy", "bell", "whisk", "ladle", "spatula",
                 "grater", "corkscrew", "thermos", "iron", "razor", "ring", "jewelry", "stopwatch", "trumpet", "saxophone",
                 "trombone", "tuba", "toolbox", "stapler", "nail", "scale", "caliper", "lighter", "candlestick"],
        .glassCeramic: ["cup", "mug", "glass", "glassware", "ceramic", "bowl", "plate", "vase", "jar", "decanter", "eyeglasses", "sunglasses", "goggles",
                        "mirror", "teapot", "porcelain", "tableware", "ashtray", "hourglass", "fishbowl", "binoculars", "microscope", "telescope"],
        .fabric: ["shoe", "footwear", "sandal", "slipper", "sock", "shirt", "clothing", "hat", "cap", "beanie", "headgear", "towel", "bag", "backpack",
                  "purse", "briefcase", "suitcase", "luggage", "pillow", "blanket", "bedding", "teddy", "stuffed", "jacket", "scarf", "glove", "mitten",
                  "sneaker", "boot", "loafer", "heel", "moccasin", "jeans", "suit", "hoodie", "necktie", "bowtie", "curtain", "carpet", "wallet",
                  "sofa", "cushion", "apron", "costume", "gown", "dress", "kimono", "yarn", "rope", "mask", "belt", "tent"],
        .paperWood: ["book", "paper", "notebook", "newspaper", "chopstick", "wood", "pencil", "box", "cardboard", "carton", "chair", "stool", "bench",
                     "table", "desk", "envelope", "magazine", "ticket", "receipt", "card", "calendar", "map", "note", "origami", "bookshelf",
                     "cabinet", "crate", "easel", "guitar", "violin", "cello", "piano", "ukulele", "drum", "chess", "puzzle", "jigsaw", "broom",
                     "match", "basket", "barrel", "clothespin", "supplies"],
        .plastic: ["bottle", "plastic", "toy", "container", "bucket", "straw", "umbrella", "lego", "block", "pen", "ruler", "tape", "toothbrush",
                   "comb", "brush", "doll", "figurine", "dice", "ball", "balloon", "pacifier", "housewares", "houseware", "mop", "mallet", "helmet",
                   "frisbee", "flipper", "cooler", "cassette", "cd", "diskette", "dispenser", "hanger", "bin", "syringe"],
    ]

    /// 照單字比對會猜錯的，直接指定
    private static let materialOverrides: [String: Material] = [
        "tin_can": .metal, "board_game": .plastic, "basket_container": .paperWood, "trash_can": .plastic, "watering_can": .plastic, "wine_bottle": .glassCeramic, "license_plate": .metal,
        "light_bulb": .glassCeramic, "gift_card": .plastic, "credit_card": .plastic, "paper_bag": .paperWood, "chewing_gum": .food,
        "piggybank": .glassCeramic, "raw_glass": .glassCeramic, "measuring_tape": .metal, "washbasin": .glassCeramic,
        "bell_pepper": .food, "ice_cream": .food, "straw_hay": .plant, "disco_ball": .glassCeramic, "chalkboard": .paperWood,
        "whiteboard": .plastic, "skateboard": .paperWood, "cutting_board": .paperWood, "paintbrush": .paperWood, "candle": .plastic,
    ]

    /// 從 Vision 結果挑出最適合變成物靈的標籤：信心最高、不在籠統清單中，而且盡量具體。
    static func bestLabel(from labels: [VisionLabel]) -> String? {
        let usable = labels
            .sorted { $0.confidence > $1.confidence }
            .filter { !genericLabels.contains($0.identifier) }
        guard let top = usable.first else { return nil }
        guard broadLabels.contains(top.identifier) else { return top.identifier }
        // 第一名只是分類（餐具）：信心還可以的具體標籤（馬克杯）優先
        let specific = usable.first { !broadLabels.contains($0.identifier) && $0.confidence >= top.confidence * 0.2 }
        return (specific ?? top).identifier
    }

    /// 查表決定材質；查不到回傳 nil，交給 AI 從固定選項挑。
    static func material(for label: String) -> Material? {
        let lowered = label.lowercased().replacingOccurrences(of: " ", with: "_")
        if let fixed = materialOverrides[lowered] { return fixed }
        // 英文的主角在最後一個字：computer_mouse 是滑鼠、drinking_glass 是玻璃杯
        for word in lowered.split(separator: "_").reversed().map(String.init) {
            let candidates = word.hasSuffix("s") ? [word, String(word.dropLast())] : [word]
            for candidate in candidates {
                if let match = Material.allCases.first(where: { materialWords[$0]?.contains(candidate) == true }) { return match }
            }
        }
        return nil
    }

    /// 依材質與情境加權抽出元素。
    static func element<G: RandomNumberGenerator>(
        for material: Material,
        context: CaptureContext,
        using rng: inout G
    ) -> Element {
        var weights: [Element: Int] = Dictionary(uniqueKeysWithValues: Element.allCases.map { ($0, 2) })
        weights[material.elementAffinity, default: 2] += 4
        if context.isNight { weights[.dark, default: 2] += 5 }
        if context.isNoon { weights[.light, default: 2] += 4 }
        if context.isRaining == true { weights[.water, default: 2] += 5 }

        let total = weights.values.reduce(0, +)
        var pick = Int.random(in: 0..<total, using: &rng)
        // 固定順序走訪，讓同一個種子永遠抽到同一個結果
        for element in Element.allCases {
            let weight = weights[element, default: 0]
            if pick < weight { return element }
            pick -= weight
        }
        return material.elementAffinity
    }
}
