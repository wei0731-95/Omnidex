import Foundation

/// App 與 Widget 共用的「今日夥伴＋任務」資料，存在 App Group 容器。
struct WidgetSnapshot: Codable, Sendable {
    struct QuestItem: Codable, Sendable, Hashable {
        var title: String
        var progress: Int
        var target: Int
        var symbol: String
        var isDone: Bool
    }

    var trainerName: String
    var partnerName: String?
    var partnerSpecies: String?
    var partnerLevel: Int
    var partnerElementRaw: String?
    var partnerRarityRaw: String?
    var quests: [QuestItem]
    var collected: Int
    var updatedAt: Date

    static let placeholder = WidgetSnapshot(
        trainerName: "訓練家",
        partnerName: "啪嗒鞋靈",
        partnerSpecies: "拖鞋物靈",
        partnerLevel: 12,
        partnerElementRaw: "wind",
        partnerRarityRaw: "legendary",
        quests: [
            .init(title: "找一隻火屬性的金屬物靈", progress: 0, target: 1, symbol: "flame.fill", isDone: false),
            .init(title: "晚上 10 點後捕捉一次", progress: 1, target: 1, symbol: "moon.stars.fill", isDone: true),
            .init(title: "贏得一場對戰", progress: 0, target: 1, symbol: "bolt.fill", isDone: false),
        ],
        collected: 23,
        updatedAt: .now
    )
}

enum SharedStore {
    static let appGroupID = "group.com.weiwei.omnidex"
    static let widgetKind = "OmnidexPartnerWidget"

    private static var container: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID)
    }

    private static var snapshotURL: URL? { container?.appendingPathComponent("widget-snapshot.json") }
    static var partnerImageURL: URL? { container?.appendingPathComponent("widget-partner.png") }

    static func write(_ snapshot: WidgetSnapshot, partnerImage: Data?) {
        guard let snapshotURL else { return }
        if let data = try? JSONEncoder().encode(snapshot) {
            try? data.write(to: snapshotURL, options: .atomic)
        }
        if let partnerImageURL {
            if let partnerImage {
                try? partnerImage.write(to: partnerImageURL, options: .atomic)
            } else {
                try? FileManager.default.removeItem(at: partnerImageURL)
            }
        }
    }

    static func read() -> WidgetSnapshot? {
        guard let snapshotURL, let data = try? Data(contentsOf: snapshotURL) else { return nil }
        return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
    }

    static func partnerImageData() -> Data? {
        guard let partnerImageURL else { return nil }
        return try? Data(contentsOf: partnerImageURL)
    }
}
