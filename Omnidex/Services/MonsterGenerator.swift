import Foundation
import FoundationModels

// MARK: - Foundation Models 的結構化輸出

@Generable
struct GeneratedMonster {
    @Guide(description: "照片中物品的名稱，用玩家的語言，2 到 6 個字，例如「拖鞋」")
    var objectName: String

    @Guide(description: "物靈的綽號，2 到 5 個字，用物品的聲音、外形或用途玩文字，不能直接用物品名")
    var name: String

    @Guide(description: "種族名，例如「拖鞋物靈」")
    var species: String

    @Guide(description: "圖鑑描述，剛好兩句、共 30 到 60 字。第一句寫它經歷過的日常，第二句寫一個具體又好笑的小習慣")
    var dexDescription: String

    @Guide(description: "三個技能，第一個是主屬性攻擊，第二個是材質特色攻擊，第三個是輔助或回復", .count(3))
    var skills: [GeneratedSkill]

    @Guide(description: "鑑定加減分。物品越少見、越有故事，分數越高", .range(-5...5))
    var appraisalBonus: Int

    @Guide(description: "萬物博士看到它時的一句驚嘆，15 字以內")
    var doctorComment: String
}

@Generable
struct GeneratedSkill {
    @Guide(description: "技能名稱，2 到 6 個字，讓人想到這件物品怎麼用")
    var name: String

    @Guide(description: "技能效果，12 字以內，只寫動作，不寫數字")
    var effect: String

    @Guide(description: "威力", .range(30...90))
    var power: Int
}

@Generable
struct GeneratedEvolution {
    @Guide(description: "進化後的新名字，2 到 6 個字，比原本更威風")
    var name: String

    @Guide(description: "進化後的種族名")
    var species: String

    @Guide(description: "進化後的圖鑑描述，40 到 70 字，提到它變強的地方")
    var dexDescription: String

    @Guide(description: "進化後新的主屬性招式名稱，2 到 6 個字")
    var signatureSkill: String
}

@Generable
enum MaterialChoice {
    case metal, fabric, paperWood, plastic, glassCeramic, food, plant, electronic
}

@Generable
struct MaterialAnswer {
    @Guide(description: "這個物品最主要的材質")
    var material: MaterialChoice
}

// MARK: - 產生器

/// 交給 AI 的結果，不論 AI 是否可用都會有值。
struct MonsterDraft: Sendable {
    var objectName: String
    var name: String
    var species: String
    var dexDescription: String
    var skills: [Skill]
    var appraisalBonus: Int
    var doctorComment: String
    var usedAI: Bool
}

struct EvolutionDraft: Sendable {
    var name: String
    var species: String
    var dexDescription: String
    var signatureSkill: String
}

enum MonsterGenerator {

    /// 查詢模型狀態不便宜，畫面重繪時會一直被呼叫，所以快取 30 秒
    nonisolated(unsafe) private static var cachedAvailability: (value: Bool, at: Date)?

    static var isAvailable: Bool {
        if let cached = cachedAvailability, Date.now.timeIntervalSince(cached.at) < 30 { return cached.value }
        var value = false
        if case .available = SystemLanguageModel.default.availability { value = true }
        cachedAvailability = (value, .now)
        return value
    }

    /// 給 UI 顯示的不可用原因
    static var unavailableReason: String? {
        switch SystemLanguageModel.default.availability {
        case .available:
            return nil
        case .unavailable(.deviceNotEligible):
            return String(localized: "這台裝置不支援 Apple Intelligence，物靈會使用預設名稱。")
        case .unavailable(.appleIntelligenceNotEnabled):
            return String(localized: "請到「設定」開啟 Apple Intelligence，物靈才會有專屬名字與故事。")
        case .unavailable(.modelNotReady):
            return String(localized: "AI 模型下載中，稍後再試。")
        case .unavailable:
            return String(localized: "AI 目前無法使用，物靈會使用預設名稱。")
        }
    }

    static var languageInstruction: String {
        // 跟 App 實際顯示的語言一致（不是裝置地區）
        let language = Locale(identifier: Bundle.main.preferredLocalizations.first ?? "zh-Hant").language.languageCode?.identifier ?? "zh"
        switch language {
        case "en": return "Respond in English."
        case "ja": return "日本語で答えてください。"
        default: return "一律使用繁體中文（台灣用語）回答。"
        }
    }

    static var instructions: String {
        """
        你是「萬物博士」，一位熱血、愛掉書袋的物靈研究者。
        萬物皆有靈：玩家拍下日常物品，你負責替喚醒的物靈命名、撰寫圖鑑描述並設計技能。
        風格是正統冒險，帶一點幽默；不要提到任何現有遊戲、動畫或品牌角色的名字。
        \(languageInstruction)
        """
    }

    /// 命名、寫圖鑑用的指示。範例能讓裝置上的小模型寫得具體，不會每隻都是「溫暖的守護者」。
    static var writingInstructions: String {
        """
        你是「萬物博士」，研究日常物品甦醒後變成的「物靈」。玩家拍下一件物品，你替牠取名、寫圖鑑、設計三個技能。
        要具體、有畫面、帶一點幽默。不要寫「守護者」「精靈」「溫暖」「希望」「神秘力量」這種空話。
        不要提到現有的遊戲、動畫或品牌。
        範例一（拖鞋、布織、風）
        名字：啪嗒鞋靈
        圖鑑：被踩過三千次仍不放棄的室內鞋。深夜會自己走到門口，等主人回家。
        技能：疾風拖行，捲起旋風高速衝撞。啪嗒連擊，鞋底連續拍打。回家之路，想起回家的路恢復體力。
        博士：這鞋底，有故事！
        範例二（耳機、電子、雷）
        名字：迴音蝠
        圖鑑：把耳罩當翅膀的夜行物靈。聽得見三條街外的鬧鐘，總在主人睡著後偷偷把音量調小。
        技能：雷鳴音波，放大音量化為雷擊。重低音衝擊，震動空氣撞向對手。降噪結界，隔絕雜音恢復體力。
        博士：噓，牠在聽我們說話。
        名字和內容都要重新想，不可以照抄範例。
        \(languageInstruction)
        """
    }

    // MARK: 預熱

    /// 開相機時先建好的對話：模型與指令已經載入，拍完照可以馬上開始寫
    @MainActor private static var warmSession: LanguageModelSession?
    private static let promptPrefix = "物品："

    /// 開相機時呼叫。模型第一次載入要好幾秒，提早做就不會算在玩家等待的時間裡。
    @MainActor static func prewarm() {
        guard isAvailable, warmSession == nil else { return }
        let session = LanguageModelSession(instructions: writingInstructions)
        session.prewarm(promptPrefix: Prompt(promptPrefix))
        warmSession = session
    }

    /// 關掉相機時呼叫，釋放預熱好的對話
    @MainActor static func releaseWarmSession() {
        warmSession = nil
    }

    @MainActor private static func takeSession() -> LanguageModelSession {
        if let session = warmSession {
            warmSession = nil
            return session
        }
        return LanguageModelSession(instructions: writingInstructions)
    }

    /// 標籤查表失敗時，請 AI 從固定選項挑材質（最多等 4 秒）。
    static func guessMaterial(for label: String) async -> Material? {
        guard isAvailable else { return nil }
        return await withTimeout(seconds: 4) {
            let session = LanguageModelSession()
            let answer = try? await session.respond(
                to: "物品「\(label)」主要是什麼材質？",
                generating: MaterialAnswer.self
            ).content
            return answer.map { Material($0.material) }
        } ?? nil
    }

    /// 一邊寫一邊回報：先寫好的物品名、物靈名字會馬上顯示在鑑定畫面
    struct Progress: Sendable {
        var objectName: String?
        var name: String?
    }

    @MainActor
    static func generate(
        label: String,
        material: Material,
        element: Element,
        rarity: Rarity,
        onProgress: @escaping @MainActor (Progress) -> Void = { _ in }
    ) async -> MonsterDraft {
        guard isAvailable else { return fallback(label: label, material: material, element: element) }

        let session = takeSession()
        let prompt = """
        \(promptPrefix)\(LabelNames.localized(label))（\(label.replacingOccurrences(of: "_", with: " "))）
        材質：\(material.name)
        元素：\(element.name)
        初步稀有度：\(rarity.name)
        請替這隻物靈命名、寫圖鑑描述，並設計三個技能。
        """
        // 最多等 15 秒。逾時的話，已經寫好的名字、描述照樣用，缺的再補預設內容，
        // 不會因為最後幾個欄位沒寫完就整隻丟掉。
        let partial = PartialBox()
        let result: GeneratedMonster? = await withTimeout(seconds: generationLimit) { @MainActor in
            do {
                var last: GeneratedContent?
                // 正常 300 個 token 內寫完；設上限是怕小模型偶爾重複個不停，把整個時限用光
                let stream = session.streamResponse(to: prompt, generating: GeneratedMonster.self, options: GenerationOptions(maximumResponseTokens: 600))
                for try await snapshot in stream {
                    last = snapshot.rawContent
                    partial.value = snapshot.content
                    onProgress(Progress(objectName: snapshot.content.objectName, name: snapshot.content.name))
                }
                guard let last else { return nil }
                return try GeneratedMonster(last)
            } catch {
                return nil
            }
        } ?? nil

        guard let result else {
            if let salvaged = salvage(partial.value, label: label, material: material, element: element) {
                return salvaged
            }
            // 安全防護拒答、格式錯誤、什麼都還沒寫出來就逾時，一律退回預設內容
            return fallback(label: label, material: material, element: element)
        }
        return MonsterDraft(
            objectName: result.objectName,
            name: result.name,
            species: result.species,
            dexDescription: result.dexDescription,
            skills: makeSkills(result.skills, material: material, element: element),
            appraisalBonus: result.appraisalBonus,
            doctorComment: result.doctorComment,
            usedAI: true
        )
    }

    /// AI 文字最多等幾秒（裝置上通常 3～8 秒就寫完）
    static let generationLimit: Double = 15

    /// 串流寫到一半的內容：名字和描述都有了就拿來用，其他欄位補預設
    private static func salvage(_ partial: GeneratedMonster.PartiallyGenerated?, label: String, material: Material, element: Element) -> MonsterDraft? {
        guard let partial,
              let name = partial.name?.trimmingCharacters(in: .whitespacesAndNewlines), name.count >= 2,
              let rawDescription = partial.dexDescription, rawDescription.count >= 12
        else { return nil }
        let base = fallback(label: label, material: material, element: element)
        // 描述可能斷在句子中間：切到最後一個句號、驚嘆號或問號
        var description = rawDescription
        if let end = description.lastIndex(where: { "。！？!?.".contains($0) }) {
            description = String(description[...end])
        } else {
            description += "……"
        }
        let skills: [GeneratedSkill] = (partial.skills ?? []).compactMap { skill in
            guard let skillName = skill.name, !skillName.isEmpty,
                  let effect = skill.effect, !effect.isEmpty,
                  let power = skill.power else { return nil }
            return GeneratedSkill(name: skillName, effect: effect, power: power)
        }
        let objectName = partial.objectName.flatMap { $0.isEmpty ? nil : $0 } ?? base.objectName
        let species = partial.species.flatMap { $0.count >= 2 ? $0 : nil } ?? base.species
        return MonsterDraft(
            objectName: objectName,
            name: name,
            species: species,
            dexDescription: description,
            skills: makeSkills(skills, material: material, element: element),
            appraisalBonus: max(-5, min(5, partial.appraisalBonus ?? 0)),
            doctorComment: partial.doctorComment.flatMap { $0.count >= 2 ? $0 : nil } ?? base.doctorComment,
            usedAI: true
        )
    }

    static func evolve(name: String, species: String, label: String, element: Element, stage: Int) async -> EvolutionDraft {
        guard isAvailable else { return evolutionFallback(name: name, species: species, element: element, stage: stage) }
        let session = LanguageModelSession(instructions: instructions)
        let prompt = """
        物靈「\(name)」（\(species)，由 \(label) 喚醒，\(element.name)屬性）吸收了兩隻同類，即將進化到第 \(stage + 1) 型。
        請替進化後的樣子命名並寫新的圖鑑描述。
        """
        let result = await withTimeout(seconds: generationLimit) {
            try? await session.respond(to: prompt, generating: GeneratedEvolution.self).content
        } ?? nil
        guard let result else { return evolutionFallback(name: name, species: species, element: element, stage: stage) }
        return EvolutionDraft(name: result.name, species: result.species, dexDescription: result.dexDescription, signatureSkill: result.signatureSkill)
    }

    /// 技能的元素由程式決定，AI 只負責命名與敘述。
    private static func makeSkills(_ generated: [GeneratedSkill], material: Material, element: Element) -> [Skill] {
        var skills = generated.prefix(3).enumerated().map { index, skill in
            Skill(
                name: skill.name,
                effect: skill.effect,
                element: index == 0 ? element : nil,
                power: index == 2 ? 0 : max(30, min(90, skill.power)),
                isHealing: index == 2
            )
        }
        while skills.count < 3 {
            skills.append(fallbackSkills(element: element)[skills.count])
        }
        return skills
    }

    static func fallbackSkills(element: Element) -> [Skill] {
        let elementName = element.name
        return [
            Skill(name: String(localized: "\(elementName)之擊"), effect: String(localized: "以\(elementName)屬性攻擊"), element: element, power: 60, isHealing: false),
            Skill(name: String(localized: "衝撞"), effect: String(localized: "用全身撞向對手"), element: nil, power: 45, isHealing: false),
            Skill(name: String(localized: "休息"), effect: String(localized: "恢復少量 HP"), element: nil, power: 0, isHealing: true),
        ]
    }

    private static func fallback(label: String, material: Material, element: Element) -> MonsterDraft {
        let objectName = LabelNames.localized(label)
        return MonsterDraft(
            objectName: objectName,
            name: String(localized: "\(objectName)物靈"),
            species: String(localized: "\(material.name)物靈"),
            dexDescription: String(localized: "從「\(objectName)」中甦醒的物靈，身上帶著淡淡的\(element.name)屬性氣息。博士還在研究它的習性。"),
            skills: fallbackSkills(element: element),
            appraisalBonus: 0,
            doctorComment: String(localized: "嗯…這股氣息，不簡單！"),
            usedAI: false
        )
    }

    private static func evolutionFallback(name: String, species: String, element: Element, stage: Int) -> EvolutionDraft {
        let prefix = stage == 0 ? String(localized: "超・") : String(localized: "極・")
        let cleanName = name.replacingOccurrences(of: String(localized: "超・"), with: "")
        return EvolutionDraft(
            name: prefix + cleanName,
            species: species,
            dexDescription: String(localized: "吸收了同伴的力量，\(cleanName)的\(element.name)屬性之力更加濃烈，連身形都變得更威風了。"),
            signatureSkill: String(localized: "\(element.name)之怒")
        )
    }
}

private extension Material {
    init(_ choice: MaterialChoice) {
        switch choice {
        case .metal: self = .metal
        case .fabric: self = .fabric
        case .paperWood: self = .paperWood
        case .plastic: self = .plastic
        case .glassCeramic: self = .glassCeramic
        case .food: self = .food
        case .plant: self = .plant
        case .electronic: self = .electronic
        }
    }
}

/// 在時限內等工作完成；逾時就回傳 nil 並取消那個工作（不用等它真的停下來）。
func withTimeout<T: Sendable>(seconds: Double, _ work: @escaping @Sendable () async -> T) async -> T? {
    await withCheckedContinuation { (continuation: CheckedContinuation<T?, Never>) in
        let once = ResumeOnce(continuation)
        let worker = Task {
            let value = await work()
            once.resume(value)
        }
        Task {
            try? await Task.sleep(for: .seconds(seconds))
            if once.resume(nil) { worker.cancel() }
        }
    }
}

/// 串流中最後一份寫到一半的內容（只在主執行緒讀寫）
private final class PartialBox: @unchecked Sendable {
    var value: GeneratedMonster.PartiallyGenerated?
}

/// 只讓 continuation 被 resume 一次
private final class ResumeOnce<T: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<T?, Never>?

    init(_ continuation: CheckedContinuation<T?, Never>) {
        self.continuation = continuation
    }

    @discardableResult
    func resume(_ value: T?) -> Bool {
        lock.lock()
        let pending = continuation
        continuation = nil
        lock.unlock()
        pending?.resume(returning: value)
        return pending != nil
    }
}
