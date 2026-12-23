import SwiftUI
import SwiftData
import WidgetKit

enum AppTab: Hashable {
    case dex, doctor, battle, profile

    /// 由左到右的順序（切換分頁時決定滑動方向）
    var order: Int {
        switch self {
        case .dex: 0
        case .doctor: 1
        case .battle: 2
        case .profile: 3
        }
    }
}

enum AppPhase: Equatable { case launching, onboarding, auth, main }

struct ToastMessage: Identifiable, Equatable {
    let id = UUID()
    var icon: String
    var title: String
    var message: String?
    var tint: Color = Theme.gold
}

/// 每個帳號各自一份的訓練家資料（UserDefaults）
struct TrainerData: Codable, Equatable {
    var name: String = ""
    var exp: Int = 0
    var wins: Int = 0
    var losses: Int = 0
    var friendCode: String = ""
    var partnerID: String?
    var defenseIDs: [String] = []
    var demoBackup: DemoBackup?
    /// 經驗糖果：餵給物靈加經驗值
    var candies: Int = 0
    var lastCheckInKey: String?
    var checkInStreak: Int = 0
    var checkInTotal: Int = 0
    /// 挑戰塔通過的最高樓層
    var towerBest: Int = 0
    /// 成就 → 解鎖時間
    var achievements: [String: Date] = [:]
    var giftsSent: Int = 0
    /// 背包內鬥：今天的日期鍵、今天打了幾場、今天拿了幾顆糖果
    var brawlDayKey: String?
    var brawlMatchesToday: Int = 0
    var brawlCandiesToday: Int = 0
    /// 物靈 ID → 內鬥戰績
    var brawlRecords: [String: BrawlRecord] = [:]
    /// 猜中勝負（含押中冠軍）的次數、辦完的淘汰賽場數
    var brawlCorrectPicks: Int = 0
    var brawlTournaments: Int = 0
    /// 物靈 ID → 好感度點數
    var bondPoints: [String: Int] = [:]
    /// 今天的日期鍵、今天摸摸加了幾次好感
    var bondDayKey: String?
    var bondPetsToday: Int = 0
    /// 最後一次打開任務寶箱的日期鍵
    var questChestKey: String?

    struct DemoBackup: Codable, Equatable {
        var exp: Int
        var wins: Int
        var losses: Int
        var partnerID: String?
        var defenseIDs: [String]
    }
}

extension TrainerData {
    /// 舊版存檔沒有新欄位，缺的就用預設值
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        exp = try c.decodeIfPresent(Int.self, forKey: .exp) ?? 0
        wins = try c.decodeIfPresent(Int.self, forKey: .wins) ?? 0
        losses = try c.decodeIfPresent(Int.self, forKey: .losses) ?? 0
        friendCode = try c.decodeIfPresent(String.self, forKey: .friendCode) ?? ""
        partnerID = try c.decodeIfPresent(String.self, forKey: .partnerID)
        defenseIDs = try c.decodeIfPresent([String].self, forKey: .defenseIDs) ?? []
        demoBackup = try c.decodeIfPresent(DemoBackup.self, forKey: .demoBackup)
        candies = try c.decodeIfPresent(Int.self, forKey: .candies) ?? 0
        lastCheckInKey = try c.decodeIfPresent(String.self, forKey: .lastCheckInKey)
        checkInStreak = try c.decodeIfPresent(Int.self, forKey: .checkInStreak) ?? 0
        checkInTotal = try c.decodeIfPresent(Int.self, forKey: .checkInTotal) ?? 0
        towerBest = try c.decodeIfPresent(Int.self, forKey: .towerBest) ?? 0
        achievements = try c.decodeIfPresent([String: Date].self, forKey: .achievements) ?? [:]
        giftsSent = try c.decodeIfPresent(Int.self, forKey: .giftsSent) ?? 0
        brawlDayKey = try c.decodeIfPresent(String.self, forKey: .brawlDayKey)
        brawlMatchesToday = try c.decodeIfPresent(Int.self, forKey: .brawlMatchesToday) ?? 0
        brawlCandiesToday = try c.decodeIfPresent(Int.self, forKey: .brawlCandiesToday) ?? 0
        brawlRecords = try c.decodeIfPresent([String: BrawlRecord].self, forKey: .brawlRecords) ?? [:]
        brawlCorrectPicks = try c.decodeIfPresent(Int.self, forKey: .brawlCorrectPicks) ?? 0
        brawlTournaments = try c.decodeIfPresent(Int.self, forKey: .brawlTournaments) ?? 0
        bondPoints = try c.decodeIfPresent([String: Int].self, forKey: .bondPoints) ?? [:]
        bondDayKey = try c.decodeIfPresent(String.self, forKey: .bondDayKey)
        bondPetsToday = try c.decodeIfPresent(Int.self, forKey: .bondPetsToday) ?? 0
        questChestKey = try c.decodeIfPresent(String.self, forKey: .questChestKey)
    }
}

/// App 的中樞：帳號、訓練家資料、任務、對戰紀錄、雲端同步、Widget。
@MainActor
@Observable
final class AppModel {
    let cloud = CloudService.shared
    let chat = DoctorChat()

    private(set) var container: ModelContainer?
    private(set) var storeKey: String?
    private(set) var trainer = TrainerData()

    var hasOnboarded: Bool {
        didSet { UserDefaults.standard.set(hasOnboarded, forKey: "hasOnboarded") }
    }
    var offlineMode: Bool {
        didSet { UserDefaults.standard.set(offlineMode, forKey: "offlineMode") }
    }

    var selectedTab: AppTab = .dex
    /// 從 omnidex://friend/OMNI-1234 連結帶進來、等著填進好友碼欄位
    var pendingFriendCode: String?
    var isCapturePresented = false
    /// 玩家關掉畫面、留在背景跑的鑑定
    var backgroundCaptures: [CapturePipeline] = []
    /// 正在請顯卡電腦重畫的物靈
    var gpuPainting: Set<String> = []
    /// 輸入框聚焦時把分頁列收起來
    var isTabBarHidden = false
    var toast: ToastMessage?
    var remoteFriends: [String: RemoteTrainer] = [:]
    var isLoadingFriends = false
    /// 待顯示的成就解鎖橫幅（一次解鎖好幾個會併成一則）
    var achievementBanners: [[Achievement]] = []
    var isCheckInPresented = false

    @ObservationIgnored private var syncTask: Task<Void, Never>?
    @ObservationIgnored var candyPushTask: Task<Void, Never>?

    init() {
        hasOnboarded = UserDefaults.standard.bool(forKey: "hasOnboarded")
        offlineMode = UserDefaults.standard.bool(forKey: "offlineMode")
    }

    var context: ModelContext? { container?.mainContext }

    // MARK: 階段

    var phase: AppPhase {
        if !hasOnboarded { return .onboarding }
        if cloud.isConfigured && !cloud.authResolved { return .launching }
        if cloud.isSignedIn || offlineMode || !cloud.isConfigured && offlineMode { return container == nil ? .launching : .main }
        return .auth
    }

    /// 啟動或登入狀態改變時呼叫：切到對應帳號的資料庫
    func syncSession() {
        if let uid = cloud.uid {
            if storeKey != uid {
                offlineMode = false
                activate(storeKey: uid)
                Task { await bootstrapCloud() }
            }
        } else if offlineMode {
            if storeKey != "local" { activate(storeKey: "local") }
        } else {
            container = nil
            storeKey = nil
        }
    }

    private func activate(storeKey key: String) {
        LaunchTimer.mark("activate start")
        defer { LaunchTimer.mark("activate done") }
        let url = URL.applicationSupportDirectory.appending(path: "Omnidex-\(key).store")
        let schema = Schema([Monster.self, Quest.self, BattleLog.self, Friend.self])
        do {
            try FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
            container = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: url))
        } catch {
            print("ModelContainer failed: \(error)")
            container = try? ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: true))
        }
        storeKey = key
        if let data = UserDefaults.standard.data(forKey: "trainer.\(key)"),
           let decoded = try? JSONDecoder().decode(TrainerData.self, from: data) {
            trainer = decoded
        } else {
            trainer = TrainerData()
        }
        chat.reset()
        // 圖鑑第一頁的圖先在背景解好，主畫面一出來就有圖
        let firstPage = ((try? container?.mainContext.fetch({
            var d = FetchDescriptor<Monster>(sortBy: [SortDescriptor(\.dexNumber)])
            d.fetchLimit = 10
            return d
        }())) ?? []).map(ImageStore.DisplaySource.init)
        Task.detached(priority: .userInitiated) { await ImageStore.prewarm(firstPage, size: .tile) }
        refreshDailyQuests()
        // Widget 與成就不急，等主畫面畫好再做
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(700))
            guard let self, self.storeKey == key else { return }
            self.updateWidget()
            self.evaluateAchievements()
        }
    }

    private func persistTrainer() {
        guard let storeKey, let data = try? JSONEncoder().encode(trainer) else { return }
        UserDefaults.standard.set(data, forKey: "trainer.\(storeKey)")
    }

    func updateTrainer(_ change: (inout TrainerData) -> Void) {
        change(&trainer)
        persistTrainer()
    }

    // MARK: 帳號流程

    func finishOnboarding() {
        withAnimation(.smooth) { hasOnboarded = true }
    }

    func startOffline(name: String) {
        offlineMode = true
        activate(storeKey: "local")
        if trainer.name.isEmpty {
            updateTrainer {
                $0.name = name
                $0.friendCode = "OMNI-" + String(format: "%04d", Int.random(in: 1000...9999))
            }
        }
    }

    func signOut() {
        cancelBackgroundCaptures()
        cloud.signOut()
        offlineMode = false
        container = nil
        storeKey = nil
        remoteFriends = [:]
        chat.reset()
    }

    /// 回到前景時：登入了卻還沒有好友碼（上次連不上雲端），再試一次
    func retryCloudBootstrapIfNeeded() {
        guard cloud.isSignedIn, storeKey == cloud.uid, trainer.friendCode.isEmpty else { return }
        Task { await bootstrapCloud() }
    }

    /// 登入後：還原或建立雲端資料、開始監聽收卡與被挑戰
    func bootstrapCloud() async {
        guard let uid = cloud.uid else { return }
        if trainer.name.isEmpty {
            updateTrainer { $0.name = cloud.displayName ?? cloud.email?.components(separatedBy: "@").first ?? String(localized: "訓練家") }
        }
        do {
            if let remote = try await cloud.fetchTrainer(uid: uid) {
                updateTrainer {
                    if $0.friendCode.isEmpty { $0.friendCode = remote.friendCode }
                    $0.name = remote.name.isEmpty ? $0.name : remote.name
                    $0.exp = max($0.exp, remote.exp)
                    $0.wins = max($0.wins, remote.wins)
                    $0.losses = max($0.losses, remote.losses)
                    $0.towerBest = max($0.towerBest, remote.towerBest ?? 0)
                }
                // 之前連線失敗、雲端資料沒有好友碼時，補登記一組
                if trainer.friendCode.isEmpty {
                    let code = try await cloud.claimFriendCode()
                    updateTrainer { $0.friendCode = code }
                }
                await restoreMonstersIfNeeded(uid: uid)
            } else {
                let code = try await cloud.claimFriendCode()
                updateTrainer { $0.friendCode = code }
                await pushAllMonsters()
            }
        } catch {
            print("bootstrap failed: \(error)")
        }
        await pushProfileNow()
        cloud.startListening(
            onGift: { [weak self] gift in self?.receiveGift(gift) },
            onFeed: { [weak self] item in self?.receiveFeed(item) },
            onFriendsChanged: { [weak self] addedBy in
                Task { await self?.friendsChanged(addedBy: addedBy) }
            }
        )
        await loadFriends()
    }

    private func restoreMonstersIfNeeded(uid: String) async {
        guard let context else { return }
        let local = (try? context.fetchCount(FetchDescriptor<Monster>())) ?? 0
        guard local == 0, let remote = try? await cloud.fetchMonsters(of: uid), !remote.isEmpty else { return }
        for snapshot in remote {
            context.insert(Monster(snapshot: snapshot, dexNumber: snapshot.dexNumber, art: nil, receivedFrom: nil))
        }
        try? context.save()
        afterDataChange(context)
    }

    private func pushAllMonsters() async {
        guard let context else { return }
        let all = (try? context.fetch(FetchDescriptor<Monster>())) ?? []
        for monster in all where !monster.isDemo {
            await cloud.pushMonster(monster.snapshot())
        }
    }

    // MARK: 查詢小工具

    var trainerLevel: Int { Progression.trainerLevel(exp: trainer.exp) }

    func allMonsters() -> [Monster] {
        (try? context?.fetch(FetchDescriptor<Monster>(sortBy: [SortDescriptor(\.dexNumber)]))) ?? []
    }

    func monster(id: String?) -> Monster? {
        guard let id else { return nil }
        return allMonsters().first { $0.monsterID == id }
    }

    var partner: Monster? {
        let all = allMonsters()
        return all.first { $0.monsterID == trainer.partnerID } ?? all.max { $0.power < $1.power }
    }

    var defenseTeam: [Monster] {
        let all = allMonsters()
        let chosen = trainer.defenseIDs.compactMap { id in all.first { $0.monsterID == id } }
        if chosen.count >= min(3, all.count) { return Array(chosen.prefix(3)) }
        let fill = all.filter { m in !chosen.contains { $0.monsterID == m.monsterID } }.sorted { $0.power > $1.power }
        return Array((chosen + fill).prefix(3))
    }

    func todaysQuests() -> [Quest] {
        let key = Progression.dateKey(.now)
        let quests = (try? context?.fetch(FetchDescriptor<Quest>(predicate: #Predicate { $0.dateKey == key }, sortBy: [SortDescriptor(\.slot)]))) ?? []
        return quests
    }

    func captureStreak() -> Int {
        Progression.streak(captureDates: allMonsters().filter { $0.receivedFrom == nil }.map(\.capturedAt))
    }

    func digest() -> DexDigest {
        let all = allMonsters()
        let entries = all.map { m in
            let others = all.filter { $0.sourceLabel == m.sourceLabel && $0.monsterID != m.monsterID }.count
            return DexDigest.Entry(
                name: m.name, species: m.species, sourceName: m.displaySourceName, element: m.element, material: m.material,
                rarity: m.rarity, level: m.level, power: m.power, isShiny: m.isShiny,
                canEvolve: Progression.canEvolve(stage: m.evolutionStage, sameLabelOthers: others)
            )
        }
        let quests = todaysQuests().map { DexDigest.QuestLine(title: $0.spec.title, progress: $0.progress, target: $0.target, reward: $0.rewardExp) }
        return DexDigest(trainerName: trainer.name, entries: entries, quests: quests, wins: trainer.wins, losses: trainer.losses)
    }

    // MARK: 每日任務

    func refreshDailyQuests() {
        guard let context else { return }
        let key = Progression.dateKey(.now)
        let all = (try? context.fetch(FetchDescriptor<Quest>())) ?? []
        if !all.contains(where: { $0.dateKey == key }) {
            let hasFriends = ((try? context.fetchCount(FetchDescriptor<Friend>())) ?? 0) > 0
            for (slot, spec) in QuestEngine.dailySpecs(dateKey: key, salt: storeKey ?? "", hasFriends: hasFriends).enumerated() {
                context.insert(Quest(dateKey: key, slot: slot, spec: spec))
            }
        }
        // 清掉 7 天前的任務
        let cutoff = Progression.dateKey(Calendar.current.date(byAdding: .day, value: -7, to: .now) ?? .now)
        for quest in all where quest.dateKey < cutoff { context.delete(quest) }
        try? context.save()
    }

    func applyQuestEvent(_ event: QuestEvent) {
        var completed: [Quest] = []
        for quest in todaysQuests() where !quest.isCompleted {
            let step = QuestEngine.increment(for: quest.spec, event: event)
            guard step > 0 else { continue }
            quest.progress = min(quest.target, quest.progress + step)
            if quest.isCompleted { completed.append(quest) }
        }
        try? context?.save()
        if let first = completed.first {
            SoundFX.shared.play(.questDone)
            showToast(icon: "checkmark.seal.fill", title: String(localized: "任務完成！"), message: first.spec.title, tint: Theme.success)
        }
        updateWidget()
    }

    func claim(_ quest: Quest) {
        guard quest.isCompleted, !quest.isClaimed else { return }
        quest.isClaimed = true
        grantTrainerExp(quest.rewardExp)
        if let partner {
            grantExp(quest.rewardExp / 2, to: [partner])
        }
        try? context?.save()
        SoundFX.shared.play(.levelUp)
        Haptics.success()
        scheduleSync()
        updateWidget()
    }

    // MARK: 經驗值

    func grantTrainerExp(_ amount: Int) {
        let before = trainerLevel
        updateTrainer { $0.exp += amount }
        if trainerLevel > before {
            showToast(icon: "star.circle.fill", title: String(localized: "訓練家升級！"), message: String(localized: "現在是 Lv \(trainerLevel)"))
        }
    }

    /// 回傳每隻升了幾級
    @discardableResult
    func grantExp(_ amount: Int, to monsters: [Monster]) -> [String: Int] {
        var result: [String: Int] = [:]
        for monster in monsters {
            var level = monster.level
            var exp = monster.exp
            var stats = monster.stats
            let gained = Progression.addExp(amount, level: &level, exp: &exp, stats: &stats, material: monster.material)
            monster.level = level
            monster.exp = exp
            monster.stats = stats
            result[monster.monsterID] = gained
        }
        try? context?.save()
        return result
    }

    // MARK: 捕捉

    func didCapture(_ monster: Monster, context captureContext: CaptureContext) {
        guard let context else { return }
        // 鑑定期間可能有背景鑑定先收進圖鑑，編號在這裡才定，才不會兩隻同號
        monster.dexNumber = (allMonsters().map(\.dexNumber).max() ?? 0) + 1
        context.insert(monster)
        try? context.save()
        grantTrainerExp(20)
        if trainer.partnerID == nil { updateTrainer { $0.partnerID = monster.monsterID } }
        applyQuestEvent(.captured(
            element: monster.element, material: monster.material, rarity: monster.rarity,
            isNight: captureContext.isNight, isNewPlace: captureContext.isNewPlace
        ))
        FlipCardTip.hasCapturedMonster = true
        GiftTip.monsterCount = allMonsters().count
        pushToCloud(monster)
        afterDataChange(context)
    }

    /// 捕捉時插圖太慢、卡片先揭曉；插圖畫好後在這裡存檔並同步
    func lateArtArrived(for monster: Monster) {
        artChanged(monster)
    }

    // MARK: 進化

    func evolutionPartners(for monster: Monster) -> [Monster] {
        allMonsters()
            .filter { $0.sourceLabel == monster.sourceLabel && $0.monsterID != monster.monsterID }
            .sorted { ($0.level, $0.rarityScore) < ($1.level, $1.rarityScore) }
    }

    func canEvolve(_ monster: Monster) -> Bool {
        Progression.canEvolve(stage: monster.evolutionStage, sameLabelOthers: evolutionPartners(for: monster).count)
    }

    /// 吸收兩隻同類並進化。回傳是否成功。
    func evolve(_ monster: Monster, absorbing absorbed: [Monster]) async -> Bool {
        guard let context, absorbed.count >= Progression.evolutionCost, monster.evolutionStage < Progression.maxEvolutionStage else { return false }
        // 文字和插圖同時生成
        let newStage = monster.evolutionStage + 1
        let artTask = Task { await ArtGenerator.generateData(label: monster.sourceLabel, element: monster.element, evolved: newStage) }
        let draft = await MonsterGenerator.evolve(
            name: monster.name, species: monster.species, label: monster.sourceLabel,
            element: monster.element, stage: monster.evolutionStage
        )
        // 插圖最多再等一下；還沒畫好就先揭曉，畫好再自動換上（不讓儀式卡在「進化中」）
        let waited = await withTimeout(seconds: Self.evolutionArtGrace) { await artTask.value }
        let artData = waited ?? nil
        if waited == nil {
            let id = monster.monsterID
            Task { [weak self] in
                guard let data = await artTask.value else { return }
                self?.evolutionArtArrived(data, monsterID: id, stage: newStage)
            }
        }

        monster.name = draft.name
        monster.species = draft.species
        monster.dexDescription = draft.dexDescription
        monster.stats = Progression.evolvedStats(monster.stats)
        monster.rarityScore = Progression.evolvedScore(monster.rarityScore)
        monster.rarity = max(monster.rarity, Rarity(score: monster.rarityScore))
        monster.evolutionStage += 1
        if var first = monster.skills.first {
            first.name = draft.signatureSkill
            first.power = min(95, first.power + 10)
            monster.skills[0] = first
        }
        if let artData { applyEvolvedArt(artData, to: monster) }
        ImageStore.invalidate(monster.monsterID)
        let bonusExp = absorbed.reduce(0) { $0 + $1.exp / 2 + $1.level * 10 }

        for other in absorbed.prefix(Progression.evolutionCost) {
            if trainer.partnerID == other.monsterID { updateTrainer { $0.partnerID = monster.monsterID } }
            updateTrainer {
                $0.defenseIDs.removeAll { $0 == other.monsterID }
                $0.bondPoints[other.monsterID] = nil
            }
            let id = other.monsterID
            Task { await cloud.deleteMonster(id: id) }
            context.delete(other)
        }
        try? context.save()
        grantExp(bonusExp, to: [monster])
        applyQuestEvent(.evolved)
        pushToCloud(monster)
        afterDataChange(context)
        // 開了顯卡插圖：在背景畫進化後的樣子，畫好自動換上
        if GPUPainter.isEnabled, canPaintWithGPU(monster) { paintWithGPU(monster) }
        return true
    }

    /// 進化時插圖最多再等幾秒（文字寫完之後算起）
    static let evolutionArtGrace: Double = 10

    /// 進化的插圖比揭曉晚到：還是同一隻、同一個型態才換上
    private func evolutionArtArrived(_ data: Data, monsterID: String, stage: Int) {
        guard let monster = monster(id: monsterID), monster.evolutionStage == stage else { return }
        applyEvolvedArt(data, to: monster)
        artChanged(monster)
    }

    /// 換上進化後的插圖。原本顯示的是顯卡插圖、又不會再重畫一張時，切到新插圖，才看得到新型態。
    private func applyEvolvedArt(_ data: Data, to monster: Monster) {
        monster.artImage = data
        if monster.artSource == .gpu && !(GPUPainter.isEnabled && canPaintWithGPU(monster)) { monster.artSource = .illustration }
    }

    // MARK: 隊伍與夥伴

    func setPartner(_ monster: Monster) {
        updateTrainer { $0.partnerID = monster.monsterID }
        updateWidget()
        showToast(icon: "heart.fill", title: String(localized: "設為今日夥伴"), message: monster.name, tint: Element.fire.color)
    }

    func setDefense(_ ids: [String]) {
        updateTrainer { $0.defenseIDs = Array(ids.prefix(3)) }
        DefenseTeamTip.hasSetTeam = true
        scheduleSync()
    }

    // MARK: 對戰

    struct BattleOutcome {
        var log: BattleLog
        var levelUps: [String: Int]
        var trainerExp: Int
        var monsterExp: Int
    }

    func recordBattle(
        opponentName: String, opponentKind: OpponentKind, opponentUID: String?,
        engine: BattleEngine, myMonsters: [Monster], narrative: String
    ) -> BattleOutcome? {
        guard let context else { return nil }
        let didWin = engine.winner == .player
        let trainerExp = didWin ? 150 : 40
        let monsterExp = didWin ? 60 : 20
        let log = BattleLog(
            opponentName: opponentName, opponentKind: opponentKind, opponentUID: opponentUID, didWin: didWin,
            myKOs: engine.playerKOs, theirKOs: engine.opponentKOs, expGained: trainerExp, narrative: narrative,
            myTeamNames: engine.player.map(\.name), theirTeamNames: engine.opponent.map(\.name), seed: Int(truncatingIfNeeded: engine.seed)
        )
        context.insert(log)
        updateTrainer {
            if didWin { $0.wins += 1 } else { $0.losses += 1 }
        }
        grantTrainerExp(trainerExp)
        let levelUps = grantExp(monsterExp, to: myMonsters)
        if didWin {
            applyQuestEvent(.battleWon(vsFriend: opponentKind == .friend))
            // 一起打贏的隊友也會變親近
            for monster in myMonsters { addBond(Bond.victoryPoints, to: monster) }
        }
        if engine.playerSuperEffective > 0 { applyQuestEvent(.superEffectiveHits(engine.playerSuperEffective)) }
        try? context.save()

        myMonsters.forEach(pushToCloud)
        scheduleSync()
        updateWidget()
        evaluateAchievements()
        return BattleOutcome(log: log, levelUps: levelUps, trainerExp: trainerExp, monsterExp: monsterExp)
    }

    /// 對戰先結算（經驗、升級、獎勵馬上給），博士的戰報寫好後再補進紀錄；
    /// 打的是好友，戰報寫好才通知對方（就算玩家已經離開結算畫面也會送出）
    func publishBattleReport(_ report: String, for log: BattleLog) {
        log.narrative = report
        try? context?.save()
        guard log.opponentKind == .friend, let opponentUID = log.opponentUID else { return }
        let item = FeedItem(
            fromUid: cloud.uid ?? "", fromName: trainer.name, challengerWon: log.didWin,
            challengerKOs: log.myKOs, defenderKOs: log.theirKOs, report: report, createdAt: .now
        )
        Task { await cloud.postFeed(item, to: opponentUID) }
    }

    /// 好友挑戰了我的防守隊伍
    private func receiveFeed(_ item: FeedItem) {
        guard let context else { return }
        // 對方寫的戰報是挑戰者視角，防守方改用自己的視角描述
        let narrative = item.challengerWon
            ? String(localized: "\(item.fromName) 以 \(item.challengerKOs) : \(item.defenderKOs) 突破了你的防守隊伍，調整一下防守陣容再戰吧！")
            : String(localized: "\(item.fromName) 挑戰了你的防守隊伍，你的隊伍以 \(item.defenderKOs) : \(item.challengerKOs) 守住了陣地！")
        let log = BattleLog(
            date: item.createdAt, opponentName: item.fromName, opponentKind: .friend, opponentUID: item.fromUid,
            didWin: !item.challengerWon, myKOs: item.defenderKOs, theirKOs: item.challengerKOs,
            expGained: item.challengerWon ? 0 : 30, narrative: narrative,
            myTeamNames: defenseTeam.map(\.name), theirTeamNames: [], seed: 0, isDefense: true
        )
        context.insert(log)
        updateTrainer {
            if item.challengerWon { $0.losses += 1 } else { $0.wins += 1 }
        }
        if !item.challengerWon { grantTrainerExp(30) }
        try? context.save()
        showToast(
            icon: item.challengerWon ? "shield.slash.fill" : "shield.fill",
            title: item.challengerWon ? String(localized: "防守失敗") : String(localized: "防守成功！"),
            message: String(localized: "\(item.fromName) 挑戰了你的防守隊伍"),
            tint: item.challengerWon ? Theme.danger : Theme.success
        )
        scheduleSync()
    }

    // MARK: 好友與送卡

    func loadFriends() async {
        guard cloud.isSignedIn, let context else { return }
        isLoadingFriends = true
        defer { isLoadingFriends = false }
        guard let friends = try? await cloud.fetchFriends() else { return }
        remoteFriends = Dictionary(uniqueKeysWithValues: friends.map { ($0.uid, $0) })
        let cached = (try? context.fetch(FetchDescriptor<Friend>())) ?? []
        for stale in cached where remoteFriends[stale.uid] == nil { context.delete(stale) }
        for remote in friends {
            if let existing = cached.first(where: { $0.uid == remote.uid }) {
                existing.name = remote.name
                existing.level = remote.level
                existing.teamPower = remote.teamPower
                existing.wins = remote.wins
                existing.friendCode = remote.friendCode
            } else {
                context.insert(Friend(uid: remote.uid, name: remote.name, friendCode: remote.friendCode, level: remote.level, teamPower: remote.teamPower, wins: remote.wins))
            }
        }
        try? context.save()
        evaluateAchievements()
    }

    /// 雲端好友名單變了：重新載入，並通知「誰剛加了你」
    func friendsChanged(addedBy: [String]) async {
        let known = Set(remoteFriends.keys)
        await loadFriends()
        for uid in addedBy where !known.contains(uid) {
            guard let friend = remoteFriends[uid] else { continue }
            SoundFX.shared.play(.questDone)
            Haptics.success()
            showToast(icon: "person.fill.badge.plus", title: String(localized: "新好友！"), message: String(localized: "\(friend.name) 加你為好友了"), tint: Theme.success)
        }
    }

    func addFriend(code: String) async throws -> RemoteTrainer {
        let trainer = try await cloud.addFriend(code: code)
        await loadFriends()
        SoundFX.shared.play(.questDone)
        return trainer
    }

    /// 先送到雲端；畫面關掉後再呼叫 removeMonster 把它從圖鑑拿掉
    func sendGift(monsterID: String, to friend: Friend) async throws {
        guard let monster = monster(id: monsterID) else { return }
        let snapshot = monster.snapshot()
        let hasOwnArt = monster.activeAssetName == nil
        let art = hasOwnArt ? ImageStore.thumbnailBase64(for: monster, maxSide: 512) : nil
        try await cloud.sendGift(snapshot, art: art, to: friend.uid, fromName: trainer.name)
        updateTrainer { $0.giftsSent += 1 }
        SoundFX.shared.play(.send)
        Haptics.success()
        showToast(icon: "paperplane.fill", title: String(localized: "已送出"), message: String(localized: "「\(snapshot.name)」飛向 \(friend.name) 的圖鑑了"), tint: Element.dark.color)
    }

    func removeMonster(id: String) {
        guard let context, let monster = monster(id: id) else { return }
        if trainer.partnerID == id { updateTrainer { $0.partnerID = nil } }
        updateTrainer {
            $0.defenseIDs.removeAll { $0 == id }
            $0.brawlRecords[id] = nil
            $0.bondPoints[id] = nil
        }
        context.delete(monster)
        try? context.save()
        afterDataChange(context)
    }

    private func receiveGift(_ gift: GiftItem) {
        guard let context else { return }
        let all = allMonsters()
        if all.contains(where: { $0.monsterID == gift.monster.id }) { return }
        let number = (all.map(\.dexNumber).max() ?? 0) + 1
        let art = gift.art.flatMap { Data(base64Encoded: $0) }
        let monster = Monster(snapshot: gift.monster, dexNumber: number, art: art, receivedFrom: gift.fromName)
        context.insert(monster)
        try? context.save()
        SoundFX.shared.play(.rareReveal)
        Haptics.success()
        showToast(icon: "gift.fill", title: String(localized: "收到禮物！"), message: String(localized: "\(gift.fromName) 送你一隻「\(gift.monster.name)」"), tint: Element.dark.color)
        pushToCloud(monster)
        afterDataChange(context)
    }

    // MARK: 示範資料

    func applyDemoProfile(partnerID: String?, defense: [String]) {
        updateTrainer {
            if $0.demoBackup == nil {
                $0.demoBackup = .init(exp: $0.exp, wins: $0.wins, losses: $0.losses, partnerID: $0.partnerID, defenseIDs: $0.defenseIDs)
            }
            $0.exp = max($0.exp, 14 * 14 * 60 + 600)
            $0.wins += 12
            $0.losses += 5
            $0.partnerID = partnerID
            $0.defenseIDs = defense
        }
    }

    func revertDemoProfile() {
        updateTrainer {
            guard let backup = $0.demoBackup else { return }
            $0.exp = backup.exp
            $0.wins = backup.wins
            $0.losses = backup.losses
            $0.partnerID = backup.partnerID
            $0.defenseIDs = backup.defenseIDs
            $0.demoBackup = nil
        }
    }

    // MARK: 同步與 Widget

    /// 把一隻物靈同步到雲端。示範物靈只存在這台裝置，不上傳
    /// （以前對戰、餵糖果、進化會把示範物靈傳上去，清除示範資料後雲端還留著）
    func pushToCloud(_ monster: Monster) {
        guard !monster.isDemo, cloud.isSignedIn else { return }
        let snapshot = monster.snapshot()
        Task { await cloud.pushMonster(snapshot) }
    }

    func afterDataChange(_ context: ModelContext? = nil) {
        updateWidget()
        scheduleSync()
        evaluateAchievements()
    }

    func scheduleSync() {
        syncTask?.cancel()
        syncTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.2))
            guard !Task.isCancelled else { return }
            await self?.pushProfileNow()
        }
    }

    func pushProfileNow() async {
        guard cloud.isSignedIn, let uid = cloud.uid else { return }
        let team = defenseTeam
        let remote = RemoteTrainer(
            uid: uid, name: trainer.name, friendCode: trainer.friendCode, level: trainerLevel, exp: trainer.exp,
            wins: trainer.wins, losses: trainer.losses, teamPower: team.reduce(0) { $0 + $1.power },
            collected: allMonsters().count, defenseTeam: team.map { $0.snapshot() }, updatedAt: .now,
            towerBest: trainer.towerBest
        )
        await cloud.saveTrainer(remote)
    }

    func updateWidget() {
        guard context != nil else { return }
        let partner = partner
        let quests = todaysQuests().map {
            WidgetSnapshot.QuestItem(title: $0.spec.title, progress: $0.progress, target: $0.target, symbol: $0.spec.symbol, isDone: $0.isCompleted)
        }
        let snapshot = WidgetSnapshot(
            trainerName: trainer.name, partnerName: partner?.name, partnerSpecies: partner?.species,
            partnerLevel: partner?.level ?? 1, partnerElementRaw: partner?.elementRaw, partnerRarityRaw: partner?.rarityRaw,
            quests: quests, collected: allMonsters().count, updatedAt: .now
        )
        let image = partner.flatMap { ImageStore.widgetImageData(for: $0) }
        SharedStore.write(snapshot, partnerImage: image)
        WidgetCenter.shared.reloadAllTimelines()
    }

    // MARK: 提示

    func showToast(icon: String, title: String, message: String? = nil, tint: Color = Theme.gold) {
        let toast = ToastMessage(icon: icon, title: title, message: message, tint: tint)
        withAnimation(.spring(duration: 0.45, bounce: 0.3)) { self.toast = toast }
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(3.2))
            guard let self, self.toast?.id == toast.id else { return }
            withAnimation(.easeOut(duration: 0.3)) { self.toast = nil }
        }
    }
}
