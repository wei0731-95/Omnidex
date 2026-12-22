import Foundation
import FoundationModels
import Observation

// MARK: - 圖鑑摘要（給 Tool calling 查詢）

/// 從 SwiftData 取出的圖鑑快照。每次提問前更新，Tool 讀的是真實資料。
struct DexDigest: Sendable {
    struct Entry: Sendable {
        var name: String
        var species: String
        var sourceName: String
        var element: Element
        var material: Material
        var rarity: Rarity
        var level: Int
        var power: Int
        var isShiny: Bool
        var canEvolve: Bool
    }

    struct QuestLine: Sendable {
        var title: String
        var progress: Int
        var target: Int
        var reward: Int
    }

    var trainerName: String
    var entries: [Entry]
    var quests: [QuestLine]
    var wins: Int
    var losses: Int

    var count: Int { entries.count }

    var missingElements: [Element] {
        let owned = Set(entries.map(\.element))
        return Element.allCases.filter { !owned.contains($0) }
    }

    var missingMaterials: [Material] {
        let owned = Set(entries.map(\.material))
        return Material.allCases.filter { !owned.contains($0) }
    }

    func missingCombos(limit: Int = 4) -> [(Element, Material)] {
        let owned = Set(entries.map { "\($0.element.rawValue)-\($0.material.rawValue)" })
        var result: [(Element, Material)] = []
        for material in Material.allCases {
            for element in Element.allCases where !owned.contains("\(element.rawValue)-\(material.rawValue)") {
                result.append((element, material))
            }
        }
        // 優先推薦「材質本來就容易帶出的元素」或情境容易觸發的組合
        result.sort { lhs, rhs in
            let l = lhs.1.elementAffinity == lhs.0 ? 0 : 1
            let r = rhs.1.elementAffinity == rhs.0 ? 0 : 1
            return l < r
        }
        return Array(result.prefix(limit))
    }

    func strongest(_ n: Int = 3) -> [Entry] {
        Array(entries.sorted { $0.power > $1.power }.prefix(n))
    }

    var evolvable: [Entry] { entries.filter(\.canEvolve) }

    func countBy<T: Hashable>(_ key: (Entry) -> T) -> [T: Int] {
        entries.reduce(into: [:]) { $0[key($1), default: 0] += 1 }
    }
}

/// 執行緒安全的小盒子，讓 Tool 拿到最新的圖鑑摘要並記錄被呼叫
final class DoctorToolContext: @unchecked Sendable {
    private let lock = NSLock()
    private var _digest: DexDigest
    private var _calls: [String] = []

    init(digest: DexDigest) { _digest = digest }

    var digest: DexDigest {
        get { lock.withLock { _digest } }
        set { lock.withLock { _digest = newValue } }
    }

    func record(_ name: String) { lock.withLock { _calls.append(name) } }

    func drainCalls() -> [String] {
        lock.withLock {
            let calls = _calls
            _calls = []
            return calls
        }
    }
}

// MARK: - Tools

struct DexLookupTool: Tool {
    let name = "lookupDex"
    let description = "查詢玩家的物靈圖鑑：總覽、還缺的元素或材質或組合、最強的物靈、可以進化的物靈。回答圖鑑相關問題前一定要先呼叫。"
    let context: DoctorToolContext

    @Generable
    enum Topic {
        case overview, missingElements, missingMaterials, missingCombinations, strongest, evolvable
    }

    @Generable
    struct Arguments {
        @Guide(description: "要查詢的內容")
        var topic: Topic
    }

    func call(arguments: Arguments) async throws -> String {
        context.record(name)
        let digest = context.digest
        return DoctorKnowledge.answer(topic: arguments.topic, digest: digest)
    }
}

struct QuestLookupTool: Tool {
    let name = "lookupQuestsAndRecord"
    let description = "查詢玩家今天的 3 個每日任務進度，以及對戰勝敗紀錄。"
    let context: DoctorToolContext

    @Generable
    struct Arguments {
        @Guide(description: "固定填 true")
        var include: Bool
    }

    func call(arguments: Arguments) async throws -> String {
        context.record(name)
        return DoctorKnowledge.questText(context.digest)
    }
}

/// 不靠 AI 也能用的資料查詢（Tool 與備案共用）
enum DoctorKnowledge {
    static func answer(topic: DexLookupTool.Topic, digest: DexDigest) -> String {
        switch topic {
        case .overview:
            let byRarity = digest.countBy(\.rarity)
            let byElement = digest.countBy(\.element)
            let rarityText = Rarity.allCases.reversed().map { "\($0.name) \(byRarity[$0, default: 0])" }.joined(separator: "、")
            let elementText = Element.allCases.map { "\($0.name) \(byElement[$0, default: 0])" }.joined(separator: "、")
            return "圖鑑共 \(digest.count) 隻。稀有度：\(rarityText)。元素：\(elementText)。"
        case .missingElements:
            let missing = digest.missingElements
            return missing.isEmpty ? "六種元素都收集到了。" : "還沒有的元素：\(missing.map(\.name).joined(separator: "、"))。"
        case .missingMaterials:
            let missing = digest.missingMaterials
            return missing.isEmpty ? "八種材質都收集到了。" : "還沒有的材質：\(missing.map(\.name).joined(separator: "、"))。"
        case .missingCombinations:
            let combos = digest.missingCombos(limit: 4)
            return combos.isEmpty ? "所有元素 × 材質組合都有了。"
                : "還沒有的組合（舉例）：\(combos.map { "\($0.0.name) × \($0.1.name)" }.joined(separator: "、"))。"
        case .strongest:
            let top = digest.strongest(3)
            return top.isEmpty ? "圖鑑是空的。" : "戰力前三：" + top.map { "\($0.name)（\($0.element.name)・\($0.material.name)，Lv \($0.level)，戰力 \($0.power)）" }.joined(separator: "、")
        case .evolvable:
            let list = digest.evolvable
            return list.isEmpty ? "目前沒有可以進化的物靈（同一類物品要收集 3 隻）。" : "可以進化：" + list.map(\.name).joined(separator: "、")
        }
    }

    static func questText(_ digest: DexDigest) -> String {
        let quests = digest.quests.map { "\($0.title)（\($0.progress)/\($0.target)，獎勵 \($0.reward) EXP）" }.joined(separator: "；")
        return "今日任務：\(quests)。對戰紀錄 \(digest.wins) 勝 \(digest.losses) 敗。"
    }

    /// AI 不可用時，用關鍵字判斷問題，回答仍然是查真實資料
    static func fallbackReply(to question: String, digest: DexDigest) -> (text: String, usedData: Bool) {
        let q = question.lowercased()
        func has(_ words: [String]) -> Bool { words.contains { q.contains($0) } }

        if digest.count == 0 && !has(["相剋", "type", "相性", "弱點"]) {
            return (String(localized: "你的圖鑑還是空的！先按下方金色的相機鈕，拍下身邊任何東西吧。拖鞋、馬克杯都行，深夜拍更容易出稀有喔！"), true)
        }
        if has(["缺", "missing", "足り", "沒有", "まだ"]) {
            let elements = digest.missingElements
            let combos = digest.missingCombos(limit: 2)
            var text = elements.isEmpty
                ? String(localized: "了不起！六種元素你都有了。")
                : String(localized: "你的圖鑑還缺「\(elements.map(\.name).joined(separator: "、"))」屬性。")
            if let combo = combos.first {
                text += String(localized: "另外「\(combo.0.name) × \(combo.1.name)」組合也還沒出現，")
                text += hint(for: combo.0)
            }
            return (text, true)
        }
        if has(["最強", "strong", "強い", "王牌", "戰力"]) {
            let top = digest.strongest(1)
            if let best = top.first {
                return (String(localized: "目前最強的是「\(best.name)」，Lv \(best.level)、戰力 \(best.power)！\(best.element.name)屬性剋\(best.element.beats.name)，派它打頭陣準沒錯。"), true)
            }
        }
        if has(["任務", "quest", "ミッション", "今天"]) {
            let open = digest.quests.filter { $0.progress < $0.target }
            if open.isEmpty { return (String(localized: "今天的任務全部完成了，明天 00:00 我會再出新題目！"), true) }
            let text = open.map { "「\($0.title)」" }.joined(separator: "、")
            return (String(localized: "還沒完成的有 \(text)。先挑最簡單的那個下手吧！"), true)
        }
        if has(["進化", "evol", "進化"]) {
            let list = digest.evolvable
            if list.isEmpty {
                return (String(localized: "同一類物品捕捉 3 隻就能進化：選一隻當主體，吸收另外兩隻。多拍幾次同樣的東西吧！"), true)
            }
            return (String(localized: "「\(list.map(\.name).joined(separator: "、"))」已經可以進化了！到圖鑑長按它就能開始。"), true)
        }
        if has(["相剋", "type", "相性", "弱點", "屬性"]) {
            return (String(localized: "元素相剋是一個循環：火剋風、風剋雷、雷剋水、水剋火，光和暗互剋，命中剋制對象傷害 ×1.5。另外每種材質都有一個弱點元素，例如金屬怕雷、電子怕水，打中再 ×1.25！"), false)
        }
        if has(["稀有", "rare", "レア", "傳說"]) {
            return (String(localized: "稀有度看四件事：物品本身、情境、運氣和我的鑑定。深夜 22:00 後 +8、雨天 +6、第一次去的地方 +6、第一次拍到的物品 +5，疊起來就有機會出傳說！"), false)
        }
        return (String(localized: "哈哈，好問題！我目前在離線模式，能幫你查「還缺哪些屬性」「最強的物靈」「今天的任務」「哪隻可以進化」，或解說「相剋怎麼算」。"), false)
    }

    static func hint(for element: Element) -> String {
        switch element {
        case .water: String(localized: "下雨天去拍更容易出水屬性喔！")
        case .dark: String(localized: "晚上 10 點後拍，暗屬性會偏多喔！")
        case .light: String(localized: "中午 11 點到 2 點拍，光屬性比較容易出現！")
        case .fire: String(localized: "食物類物品最容易帶出火屬性，去廚房找找吧！")
        case .thunder: String(localized: "電子產品最容易帶出雷屬性，耳機、滑鼠都可以試試！")
        case .wind: String(localized: "布織品容易帶出風屬性，拖鞋、毛巾都是好目標！")
        }
    }
}

// MARK: - 聊天

struct ChatMessage: Identifiable, Equatable {
    enum Role { case user, doctor }
    let id = UUID()
    var role: Role
    var text: String
    var toolNote: String?
    var isStreaming = false
}

@MainActor
@Observable
final class DoctorChat {
    private(set) var messages: [ChatMessage] = []
    private(set) var isResponding = false

    private var session: LanguageModelSession?
    private var toolContext = DoctorToolContext(digest: DexDigest(trainerName: "", entries: [], quests: [], wins: 0, losses: 0))

    var isAIAvailable: Bool { MonsterGenerator.isAvailable }
    /// 博士回答最多等幾秒
    static let replyLimit: Double = 20

    private func makeSession() -> LanguageModelSession {
        let instructions = """
        你是「萬物博士」，熱血、愛掉書袋的物靈研究者，也是玩家的冒險嚮導。
        回答玩家關於收集、屬性相剋、任務與對戰的問題，每次回答 2 到 4 句，語氣熱情、帶點幽默。
        只要問題和玩家的圖鑑、任務或戰績有關，一定要先呼叫工具查詢真實資料，不可以臆測。
        元素相剋：火剋風、風剋雷、雷剋水、水剋火，光暗互剋，傷害 ×1.5。材質弱點：金屬怕雷、電子怕水、玻璃陶瓷怕風、食物怕暗，其餘怕火。
        深夜容易出暗屬性、雨天容易出水屬性、中午容易出光屬性。
        不要提到任何現有遊戲或動畫角色。
        \(MonsterGenerator.languageInstruction)
        """
        return LanguageModelSession(
            tools: [DexLookupTool(context: toolContext), QuestLookupTool(context: toolContext)],
            instructions: instructions
        )
    }

    func reset() {
        messages = []
        session = nil
    }

    /// 打開博士分頁時先載入模型，第一個問題回得比較快
    func prewarm() {
        guard isAIAvailable, session == nil else { return }
        let session = makeSession()
        session.prewarm()
        self.session = session
    }

    func send(_ text: String, digest: DexDigest) async {
        let question = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty, !isResponding else { return }
        isResponding = true
        defer { isResponding = false }

        messages.append(ChatMessage(role: .user, text: question))
        toolContext.digest = digest
        _ = toolContext.drainCalls()

        guard isAIAvailable else {
            try? await Task.sleep(for: .milliseconds(650))
            let reply = DoctorKnowledge.fallbackReply(to: question, digest: digest)
            let note = reply.usedData ? String(localized: "已查詢你的圖鑑（\(digest.count) 隻）") : nil
            messages.append(ChatMessage(role: .doctor, text: reply.text, toolNote: note))
            SoundFX.shared.play(.tap)
            return
        }

        if session == nil { session = makeSession() }
        messages.append(ChatMessage(role: .doctor, text: "", isStreaming: true))
        let index = messages.count - 1

        // 最多等 20 秒：模型卡住時不會一直鎖著輸入框
        let outcome: Bool? = await withTimeout(seconds: Self.replyLimit) { @MainActor [self] in
            do {
                try await self.stream(question, into: index, digest: digest)
                return true
            } catch LanguageModelSession.GenerationError.exceededContextWindowSize {
                self.session = self.makeSession()
                return (try? await self.stream(question, into: index, digest: digest)) != nil
            } catch {
                return false
            }
        }
        if outcome == nil {
            // 逾時：這個對話可能還卡在上一個請求，換一個新的
            session = nil
        }
        if outcome != true, messages[index].text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let reply = DoctorKnowledge.fallbackReply(to: question, digest: digest)
            messages[index].text = reply.text
            messages[index].toolNote = reply.usedData ? String(localized: "已查詢你的圖鑑（\(digest.count) 隻）") : nil
        }
        messages[index].isStreaming = false
        SoundFX.shared.play(.tap)
    }

    private func stream(_ question: String, into index: Int, digest: DexDigest) async throws {
        guard let session else { return }
        let stream = session.streamResponse(to: question)
        for try await snapshot in stream {
            if messages[index].toolNote == nil, !toolContext.drainCalls().isEmpty {
                messages[index].toolNote = String(localized: "已查詢你的圖鑑（\(digest.count) 隻）")
            }
            messages[index].text = snapshot.content
        }
        if messages[index].toolNote == nil, !toolContext.drainCalls().isEmpty {
            messages[index].toolNote = String(localized: "已查詢你的圖鑑（\(digest.count) 隻）")
        }
    }
}

// MARK: - 戰報

struct BattleSummary: Sendable {
    var trainerName: String
    var opponentName: String
    var didWin: Bool
    var myKOs: Int
    var theirKOs: Int
    var myTeam: [String]
    var theirTeam: [String]
    /// 例如「迴音蝠 → 不鏽鋼鍋靈（效果絕佳）」
    var highlights: [String]
    var finisher: String?
}

@Generable
struct GeneratedReport {
    @Guide(description: "戰報，2 到 3 句、60 字以內，用正統冒險、熱血播報的口吻，提到關鍵的一擊與比數")
    var report: String
}

enum BattleNarrator {
    static func report(for summary: BattleSummary) async -> String {
        guard MonsterGenerator.isAvailable else { return fallback(summary) }
        let session = LanguageModelSession(instructions: MonsterGenerator.instructions)
        let prompt = """
        請替這場物靈對戰寫戰報。
        我方訓練家：\(summary.trainerName)，隊伍：\(summary.myTeam.joined(separator: "、"))
        對手：\(summary.opponentName)，隊伍：\(summary.theirTeam.joined(separator: "、"))
        結果：\(summary.didWin ? "我方勝利" : "我方落敗")，擊倒數 \(summary.myKOs) : \(summary.theirKOs)
        關鍵時刻：\(summary.highlights.prefix(4).joined(separator: "；"))
        最後一擊：\(summary.finisher ?? "無")
        """
        // 結算畫面在等戰報：最多等 8 秒，寫不出來就用預設戰報
        let report = await withTimeout(seconds: 8) {
            try? await session.respond(to: prompt, generating: GeneratedReport.self).content.report
        } ?? nil
        return report ?? fallback(summary)
    }

    static func fallback(_ summary: BattleSummary) -> String {
        let highlight = summary.highlights.first
        if summary.didWin {
            if let highlight {
                return String(localized: "\(highlight)！最後你以 \(summary.myKOs) : \(summary.theirKOs) 擊敗了\(summary.opponentName)，漂亮的一戰。")
            }
            return String(localized: "一番激戰後，你以 \(summary.myKOs) : \(summary.theirKOs) 擊敗了\(summary.opponentName)！")
        } else {
            if let highlight {
                return String(localized: "雖然\(highlight)，最後仍以 \(summary.myKOs) : \(summary.theirKOs) 惜敗給\(summary.opponentName)。調整屬性再來一次吧！")
            }
            return String(localized: "\(summary.opponentName)技高一籌，你以 \(summary.myKOs) : \(summary.theirKOs) 落敗。想想相剋，下次一定行！")
        }
    }
}
