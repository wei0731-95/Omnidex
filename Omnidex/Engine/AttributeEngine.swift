import Foundation

/// 標籤 → 材質、情境 → 元素。純規則，不碰 UI 也不碰 AI，方便寫單元測試。
enum AttributeEngine {

    /// Vision 常給出、但太籠統沒辦法變成物靈的標籤
    static let genericLabels: Set<String> = [
        "structure", "material", "object", "indoor", "outdoor", "people", "adult",
        "child", "room", "furniture", "textile", "wood_processed", "liquid", "art",
        "document", "screenshot", "blue_sky", "sky", "interior_room"
    ]

    /// 依序比對的關鍵字。順序有意義：食物要排在玻璃陶瓷前面（cupcake 不是杯子）。
    static let materialKeywords: [(Material, [String])] = [
        (.food, ["food", "rice", "bread", "fruit", "apple", "banana", "noodle", "drink",
                 "coffee", "tea", "cake", "dessert", "meat", "vegetable", "snack", "egg",
                 "sandwich", "pizza", "burger", "dumpling", "soup", "candy", "chocolate"]),
        (.plant, ["plant", "flower", "tree", "leaf", "grass", "cactus", "succulent", "moss"]),
        (.electronic, ["phone", "computer", "laptop", "keyboard", "mouse", "headphone",
                       "earphone", "camera", "television", "monitor", "remote", "speaker",
                       "watch", "cable", "charger", "electronic", "game_controller", "tablet"]),
        (.metal, ["scissors", "key", "spoon", "fork", "knife", "coin", "tin_can", "cooking_pot", "frying_pan",
                  "wrench", "tool", "bicycle", "metal", "kettle", "lock", "faucet"]),
        (.glassCeramic, ["cup", "mug", "glass", "ceramic", "bowl", "plate", "vase", "jar",
                         "eyeglasses", "mirror", "teapot", "porcelain"]),
        (.fabric, ["shoe", "footwear", "sandal", "slipper", "sock", "shirt", "clothing",
                   "hat", "cap", "towel", "bag", "backpack", "pillow", "blanket", "teddy",
                   "jacket", "scarf", "glove", "sneaker", "boot"]),
        (.paperWood, ["book", "paper", "notebook", "chopstick", "wood", "pencil", "box",
                      "cardboard", "chair", "table", "desk", "envelope", "magazine"]),
        (.plastic, ["bottle", "plastic", "card", "toy", "container", "bucket", "straw",
                    "umbrella", "lego", "pen", "ruler", "tape"]),
    ]

    /// 從 Vision 結果挑出最適合變成物靈的標籤（信心最高、且不在籠統清單中）。
    static func bestLabel(from labels: [VisionLabel]) -> String? {
        labels
            .sorted { $0.confidence > $1.confidence }
            .first { !genericLabels.contains($0.identifier) }?
            .identifier
    }

    /// 查表決定材質；查不到回傳 nil，交給 AI 從固定選項挑。
    static func material(for label: String) -> Material? {
        let lowered = label.lowercased()
        for (material, keywords) in materialKeywords where keywords.contains(where: { lowered.contains($0) }) {
            return material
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
