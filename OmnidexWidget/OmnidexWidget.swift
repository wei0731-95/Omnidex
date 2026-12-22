import WidgetKit
import SwiftUI

struct PartnerEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
    let partnerImage: UIImage?
}

struct PartnerProvider: TimelineProvider {
    func placeholder(in context: Context) -> PartnerEntry {
        PartnerEntry(date: .now, snapshot: .placeholder, partnerImage: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (PartnerEntry) -> Void) {
        completion(entry(preview: context.isPreview))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PartnerEntry>) -> Void) {
        // 每天午夜換新任務，App 有變動時也會主動重整
        let midnight = Calendar.current.startOfDay(for: .now.addingTimeInterval(86_400))
        completion(Timeline(entries: [entry(preview: false)], policy: .after(midnight)))
    }

    private func entry(preview: Bool) -> PartnerEntry {
        let snapshot = SharedStore.read() ?? .placeholder
        let image = SharedStore.partnerImageData().flatMap(UIImage.init(data:))
        return PartnerEntry(date: .now, snapshot: snapshot, partnerImage: image)
    }
}

// MARK: - 配色

private enum WTheme {
    static let gold = Color(red: 0.95, green: 0.72, blue: 0.29)
    static let goldLight = Color(red: 1, green: 0.87, blue: 0.58)
    static let text = Color(red: 0.93, green: 0.94, blue: 0.98)
    static let secondary = Color(red: 0.64, green: 0.67, blue: 0.78)
    static let success = Color(red: 0.37, green: 0.84, blue: 0.63)

    static func element(_ raw: String?) -> Color {
        switch raw {
        case "fire": Color(red: 1, green: 0.48, blue: 0.35)
        case "water": Color(red: 0.34, green: 0.66, blue: 1)
        case "thunder": Color(red: 1, green: 0.84, blue: 0.29)
        case "wind": Color(red: 0.44, green: 0.88, blue: 0.69)
        case "light": Color(red: 1, green: 0.9, blue: 0.63)
        case "dark": Color(red: 0.7, green: 0.58, blue: 1)
        default: gold
        }
    }

    static func elementSymbol(_ raw: String?) -> String {
        switch raw {
        case "fire": "flame.fill"
        case "water": "drop.fill"
        case "thunder": "bolt.fill"
        case "wind": "wind"
        case "light": "sun.max.fill"
        case "dark": "moon.stars.fill"
        default: "sparkles"
        }
    }

    static let background = LinearGradient(
        colors: [Color(red: 0.1, green: 0.07, blue: 0.28), Color(red: 0.035, green: 0.05, blue: 0.14)],
        startPoint: .topLeading, endPoint: .bottomTrailing
    )
}

// MARK: - 畫面

struct PartnerWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: PartnerEntry

    var body: some View {
        switch family {
        case .systemMedium: medium
        default: small
        }
    }

    private var snapshot: WidgetSnapshot { entry.snapshot }
    private var tint: Color { WTheme.element(snapshot.partnerElementRaw) }
    private var doneCount: Int { snapshot.quests.filter(\.isDone).count }

    private var partnerArt: some View {
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [tint.opacity(0.55), tint.opacity(0)], center: .center, startRadius: 2, endRadius: 60))
            if let image = entry.partnerImage {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .shadow(color: tint.opacity(0.7), radius: 6)
            } else {
                Image(systemName: WTheme.elementSymbol(snapshot.partnerElementRaw))
                    .font(.system(size: 34, weight: .bold))
                    .foregroundStyle(tint)
            }
        }
    }

    private var small: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("今日夥伴")
                    .font(.system(size: 11, weight: .heavy, design: .rounded))
                    .foregroundStyle(WTheme.gold)
                Spacer()
                Text(verbatim: "\(doneCount)/\(snapshot.quests.count)")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(doneCount == snapshot.quests.count && doneCount > 0 ? WTheme.success : WTheme.secondary)
            }
            partnerArt
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            Text(snapshot.partnerName ?? String(localized: "還沒有夥伴"))
                .font(.system(size: 15, weight: .heavy, design: .rounded))
                .foregroundStyle(WTheme.text)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            if snapshot.partnerName != nil {
                Text(verbatim: "Lv \(snapshot.partnerLevel)")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(tint)
            }
        }
    }

    private var medium: some View {
        HStack(spacing: 14) {
            VStack(spacing: 4) {
                partnerArt.frame(width: 96, height: 96)
                Text(snapshot.partnerName ?? String(localized: "還沒有夥伴"))
                    .font(.system(size: 14, weight: .heavy, design: .rounded))
                    .foregroundStyle(WTheme.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if snapshot.partnerName != nil {
                    Text(verbatim: "Lv \(snapshot.partnerLevel)")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(tint)
                }
            }
            .frame(width: 110)

            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Text("今日任務")
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                        .foregroundStyle(WTheme.gold)
                    Spacer()
                    Text("已收集 \(snapshot.collected)")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(WTheme.secondary)
                }
                if snapshot.quests.isEmpty {
                    Text("打開 App 領取今天的任務")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(WTheme.secondary)
                }
                ForEach(snapshot.quests, id: \.self) { quest in
                    HStack(spacing: 7) {
                        Image(systemName: quest.isDone ? "checkmark.circle.fill" : quest.symbol)
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(quest.isDone ? WTheme.success : WTheme.goldLight)
                            .frame(width: 16)
                        Text(quest.title)
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundStyle(quest.isDone ? WTheme.secondary : WTheme.text)
                            .strikethrough(quest.isDone, color: WTheme.secondary)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                        if !quest.isDone && quest.target > 1 {
                            Text(verbatim: "\(quest.progress)/\(quest.target)")
                                .font(.system(size: 10, weight: .bold, design: .rounded))
                                .foregroundStyle(WTheme.secondary)
                        }
                    }
                }
            }
        }
    }
}

struct OmnidexPartnerWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: SharedStore.widgetKind, provider: PartnerProvider()) { entry in
            PartnerWidgetView(entry: entry)
                .containerBackground(for: .widget) { WTheme.background }
                .widgetURL(URL(string: "omnidex://capture"))
        }
        .configurationDisplayName("今日夥伴")
        .description("看看今天的夥伴物靈和每日任務進度。")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

@main
struct OmnidexWidgetBundle: WidgetBundle {
    var body: some Widget {
        OmnidexPartnerWidget()
    }
}

#Preview(as: .systemMedium) {
    OmnidexPartnerWidget()
} timeline: {
    PartnerEntry(date: .now, snapshot: .placeholder, partnerImage: nil)
}
