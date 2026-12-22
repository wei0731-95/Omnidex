import SwiftUI
import CoreLocation
import os

private let timing = Logger(subsystem: "com.weiwei.omnidex", category: "capture")

/// 串起整個捕捉流程：位置與天氣 → Vision → 屬性與稀有度引擎 → Foundation Models → Image Playground。
///
/// 為了快：
/// - 開相機時就先抓位置天氣、載入文字模型與繪圖模型（`prepare`）
/// - 照片在背景執行緒用 ImageIO 直接縮小解碼，不在主執行緒處理整張 1200 萬畫素的圖
/// - 辨識和去背分開跑，辨識完就往下走
/// - 文字和插圖同時開始生成；AI 一邊寫，名字一邊顯示
/// - 插圖太慢就先揭曉卡片，畫好再自動換上
@MainActor
@Observable
final class CapturePipeline {

    enum Stage: Equatable {
        case idle
        case analyzing    // Vision 辨識與去背
        case appraising   // 規則引擎 + AI 鑑定
        case drawing      // Image Playground 繪製插圖
        case finished
        case failed(String)

        var step: Int {
            switch self {
            case .idle: 0
            case .analyzing: 1
            case .appraising: 2
            case .drawing: 3
            case .finished: 4
            case .failed: 0
            }
        }
    }

    private(set) var stage: Stage = .idle
    private(set) var draft: Monster?
    private(set) var captureContext: CaptureContext?
    private(set) var bonusItems: [RarityEngine.BonusItem] = []
    private(set) var objectName = ""
    /// AI 正在寫的物靈名字（寫到一半也會顯示）
    private(set) var liveName = ""
    private(set) var doctorComment = ""
    private(set) var photo: UIImage?
    /// 預先模糊好的背景，畫面上不必即時模糊
    private(set) var backdrop: UIImage?
    private(set) var cutout: UIImage?
    private(set) var usedAI = false
    /// 卡片已經揭曉，但插圖還在畫
    var isArtPending: Bool { pendingArt > 0 }
    private var pendingArt = 0

    /// 插圖在揭曉之後才畫好時呼叫（已收進圖鑑的要存檔、同步）
    var onLateArt: ((Monster) -> Void)?
    /// 鑑定跑完（成功或失敗）時呼叫；玩家把畫面關掉、改在背景鑑定時由 AppModel 接手
    var onSettled: ((CapturePipeline) -> Void)?
    /// 是否已交給背景執行（畫面已關閉）
    var isInBackground = false

    /// 還在辨識、鑑定或繪圖中
    var isWorking: Bool {
        switch stage {
        case .analyzing, .appraising, .drawing: true
        default: false
        }
    }

    /// 開相機時先抓位置與天氣，拍照時就能直接用
    private(set) var location: CLLocation?
    private(set) var weather: WeatherKind?
    private(set) var placeName: String?
    private var prepareTask: Task<Void, Never>?
    private let locationProvider = LocationProvider()
    /// 每次拍照一個 ID；重拍之後，上一輪還在跑的工作就不再更新畫面
    private var runID = UUID()

    /// 文字寫完後，插圖最多再等幾秒；還沒好就先揭曉
    private let artGrace: Double = 6

    var isNight: Bool {
        let hour = Calendar.current.component(.hour, from: .now)
        return hour >= 22 || hour < 5
    }

    func prepare() {
        MonsterGenerator.prewarm()
        ArtGenerator.prewarm()
        ImageStore.warmUp()
        guard prepareTask == nil else { return }
        prepareTask = Task {
            guard let location = await locationProvider.currentLocation() else { return }
            self.location = location
            async let weather = WeatherService.current(at: location)
            async let place = PlaceNamer.name(for: location)
            self.weather = await weather
            self.placeName = await place
        }
    }

    func run(photoData: Data, existing: [Monster]) async {
        let runID = UUID()
        self.runID = runID
        draft = nil
        photo = nil
        backdrop = nil
        cutout = nil
        bonusItems = []
        objectName = ""
        liveName = ""
        doctorComment = ""
        pendingArt = 0
        let started = Date.now
        withAnimation(.smooth) { stage = .analyzing }
        prepare()

        // 0. 縮小、轉正、預先模糊背景、壓成 JPEG（都在背景執行緒）
        guard let image = await PreparedPhoto.downsample(photoData) else {
            fail(String(localized: "這張照片讀取失敗，換一張再試試看吧！"))
            return
        }
        guard runID == self.runID else { return }
        photo = UIImage(cgImage: image)
        // 背景模糊、存檔用的 JPEG 都不急，另外跑
        let jpegTask = Task.detached(priority: .utility) { ImageStore.encode(image, allowAlpha: false, quality: 0.8) }
        Task { [weak self] in
            let blurred = await Task.detached(priority: .userInitiated) { ImageStore.blurredBackdrop(image) }.value
            guard let blurred, let self, self.runID == runID else { return }
            withAnimation(.easeOut(duration: 0.4)) { self.backdrop = UIImage(cgImage: blurred) }
        }
        timing.info("capture: photo ready \(Date.now.timeIntervalSince(started), format: .fixed(precision: 2))s")

        // 1. 去背比較慢，另外跑；好了就補上畫面
        let cutoutTask = Task { await VisionService.cutout(image) }
        Task { [weak self] in
            guard let image = await cutoutTask.value, let self, self.runID == runID else { return }
            withAnimation(.spring(duration: 0.6)) { self.cutout = UIImage(cgImage: image) }
        }

        let vision = await VisionService.classify(image)
        guard runID == self.runID else { return }
        let label: String
        if let best = AttributeEngine.bestLabel(from: vision.labels) {
            label = best
        } else if !vision.classifierAvailable {
            // 沒有辨識模型的環境（模擬器）：當成神秘物品，流程照常
            label = LabelNames.mysteryObject
        } else {
            fail(String(localized: "看不出這是什麼，換個角度或靠近一點再拍一次吧！"))
            return
        }
        objectName = LabelNames.localized(label)
        timing.info("capture: label \(label, privacy: .public) \(Date.now.timeIntervalSince(started), format: .fixed(precision: 2))s")

        // 位置天氣開相機時就在抓了；最多再等一下，沒抓到就不加成，不擋住捕捉
        await waitForPrepare(upTo: 0.6)
        await atLeast(0.7, since: started)
        guard runID == self.runID else { return }

        // 2. 情境：和既有圖鑑比對新地點、第一次拍到
        let context = CaptureContext.make(
            date: .now,
            location: location,
            label: label,
            existing: existing.map { (label: $0.sourceLabel, latitude: $0.latitude, longitude: $0.longitude) },
            weather: weather,
            placeName: placeName
        )
        captureContext = context
        timing.info("capture: context \(Date.now.timeIntervalSince(started), format: .fixed(precision: 2))s")

        // 3. 規則引擎：材質、元素、初步稀有度
        let appraiseStart = Date.now
        withAnimation(.smooth) { stage = .appraising }
        #if DEBUG
        // 測試用：模擬實機 AI 很慢的情況（啟動參數 -slowAppraisal）
        if ProcessInfo.processInfo.arguments.contains("-slowAppraisal") {
            try? await Task.sleep(for: .seconds(30))
        }
        #endif
        var rng = SystemRandomNumberGenerator()
        var material = AttributeEngine.material(for: label)
        if material == nil {
            // 先看 Vision 給的其他標籤（通常是同一個東西的上下位詞），都沒有才問 AI
            material = vision.labels.lazy.compactMap { AttributeEngine.material(for: $0.identifier) }.first
        }
        if material == nil, label != LabelNames.mysteryObject {
            material = await MonsterGenerator.guessMaterial(for: label)
        }
        let finalMaterial = material ?? .plastic
        let element = AttributeEngine.element(for: finalMaterial, context: context, using: &rng)
        let preliminary = RarityEngine.preliminaryScore(label: label, material: finalMaterial, context: context, using: &rng)
        timing.info("capture: material \(Date.now.timeIntervalSince(started), format: .fixed(precision: 2))s")

        // 4. 插圖和文字同時開始：插圖只需要物品與元素，不必等文字寫完
        let artTask = Task { await ArtGenerator.generateData(label: label, element: element) }
        // 開了「顯卡插圖」：同時把去背照片傳給自己的電腦重畫（兩張都留著，之後可以切換）
        let gpuTask = startGPUArt(label: label, element: element, image: image, cutout: cutoutTask)

        // 5. AI 命名、描述、技能，以及 −5…+5 的鑑定加減分（一邊寫一邊顯示名字）
        let generated = await MonsterGenerator.generate(
            label: label, material: finalMaterial, element: element, rarity: Rarity(score: preliminary)
        ) { [weak self] progress in
            guard let self, self.runID == runID else { return }
            if let name = progress.objectName, !name.isEmpty { self.objectName = name }
            if let name = progress.name { self.liveName = name }
        }
        guard runID == self.runID else { return }
        timing.info("capture: text done (AI \(generated.usedAI)) \(Date.now.timeIntervalSince(started), format: .fixed(precision: 2))s")
        objectName = generated.objectName
        liveName = generated.name
        doctorComment = generated.doctorComment
        usedAI = generated.usedAI
        let rarity = RarityEngine.finalize(preliminary: preliminary, aiBonus: generated.appraisalBonus, using: &rng)
        let stats = StatEngine.stats(material: finalMaterial, rarity: rarity.rarity, using: &rng)
        bonusItems = RarityEngine.bonusItems(context)
        await atLeast(0.8, since: appraiseStart)
        guard runID == self.runID else { return }

        // 6. 等插圖（有上限）
        let drawStart = Date.now
        withAnimation(.smooth) { stage = .drawing }
        let art = await withTimeout(seconds: artGrace) { await artTask.value }
        let artData: Data? = art ?? nil
        let artArrived = art != nil
        let cutoutImage = await cutoutTask.value
        let cutoutData = await Task.detached(priority: .userInitiated) {
            cutoutImage.flatMap { ImageStore.encode(ImageStore.scaled($0, maxPixel: 900), allowAlpha: true) }
        }.value
        await atLeast(0.4, since: drawStart)
        guard runID == self.runID else { return }

        let monster = Monster(
            dexNumber: (existing.map(\.dexNumber).max() ?? 0) + 1,
            name: generated.name,
            species: generated.species,
            dexDescription: generated.dexDescription,
            sourceLabel: label,
            sourceName: generated.objectName,
            material: finalMaterial,
            element: element,
            rarity: rarity.rarity,
            rarityScore: rarity.score,
            isShiny: rarity.isShiny,
            stats: stats,
            skills: generated.skills,
            artImage: artData,
            cutoutImage: cutoutData,
            photo: await jpegTask.value,
            capturedAt: context.date,
            latitude: context.latitude,
            longitude: context.longitude,
            placeName: context.placeName,
            weather: context.weather
        )
        draft = monster
        withAnimation(.smooth) { stage = .finished }
        onSettled?(self)
        timing.info("capture: reveal (art \(artData != nil ? "ready" : artArrived ? "none" : "pending", privacy: .public)) \(Date.now.timeIntervalSince(started), format: .fixed(precision: 2))s")

        // 插圖還沒好：先揭曉，畫好再換上去（就算玩家已經收進圖鑑或去拍下一隻也一樣）
        if let gpuTask { deliverGPUArt(gpuTask, to: monster, runID: runID) }
        if !artArrived {
            pendingArt += 1
            // 先把回呼拿在手上：捕捉畫面關掉後這個 pipeline 會被釋放，
            // 以前用 self?.onLateArt 就拿不到，晚到的插圖不會存檔也不會同步
            let deliver = onLateArt
            Task { [weak self] in
                let data = await artTask.value
                if let data {
                    monster.artImage = data
                    ImageStore.invalidate(monster.monsterID)
                    deliver?(monster)
                }
                if let self, self.runID == runID {
                    withAnimation(.smooth) { self.pendingArt -= 1 }
                }
            }
        }
    }

    // MARK: 顯卡插圖

    private func startGPUArt(label: String, element: Element, image: CGImage, cutout: Task<CGImage?, Never>) -> Task<Data?, Never>? {
        guard GPUPainter.isEnabled, let base = GPUPainter.configuredURL else { return nil }
        let strength = GPUPainter.strength
        return Task {
            let source = await cutout.value ?? image
            let png = await Task.detached(priority: .userInitiated) { ImageStore.encode(source, allowAlpha: true) }.value
            guard let png else { return nil }
            // 電腦沒開、不在家：安靜地略過，照原本的方式出圖
            return try? await GPUPainter.paint(
                .init(image: png, object: LabelNames.promptName(label), element: element, stage: 0, strength: strength), on: base
            )
        }
    }

    private func deliverGPUArt(_ task: Task<Data?, Never>, to monster: Monster, runID: UUID) {
        pendingArt += 1
        let deliver = onLateArt
        Task { [weak self] in
            if let data = await task.value, monster.evolutionStage == 0 {
                monster.gpuArtImage = data
                monster.artSource = .gpu
                ImageStore.invalidate(monster.monsterID)
                deliver?(monster)
            }
            if let self, self.runID == runID {
                withAnimation(.smooth) { self.pendingArt -= 1 }
            }
        }
    }

    private func fail(_ message: String) {
        if !isInBackground { Haptics.error() }
        withAnimation(.smooth) { stage = .failed(message) }
        onSettled?(self)
    }

    /// 讓每個階段至少停留一下，動畫才看得清楚
    private func atLeast(_ seconds: Double, since start: Date) async {
        let remaining = seconds - Date.now.timeIntervalSince(start)
        if remaining > 0 { try? await Task.sleep(for: .seconds(remaining)) }
    }

    private func waitForPrepare(upTo seconds: Double) async {
        guard let prepareTask else { return }
        _ = await withTimeout(seconds: seconds) { await prepareTask.value }
    }

    /// 離開捕捉畫面時釋放預先載入的模型（晚到的插圖仍會畫完並存檔）
    func teardown() {
        MonsterGenerator.releaseWarmSession()
        ArtGenerator.release()
    }

    func reset() {
        runID = UUID()
        draft = nil
        photo = nil
        backdrop = nil
        cutout = nil
        bonusItems = []
        captureContext = nil
        liveName = ""
        pendingArt = 0
        withAnimation(.smooth) { stage = .idle }
    }
}

enum PreparedPhoto {
    /// 在背景執行緒把照片縮到 1024 並轉正（給 Vision 和畫面用）
    static func downsample(_ data: Data) async -> CGImage? {
        await Task.detached(priority: .userInitiated) {
            ImageStore.downsample(data, maxPixel: 1024)
        }.value
    }
}

extension RarityEngine.BonusItem {
    func title(objectName: String) -> String {
        switch kind {
        case .firstOfLabel: String(localized: "第一次捕捉到「\(objectName)」類！")
        case .night: String(localized: "深夜加成")
        case .rain: String(localized: "雨天加成")
        case .newPlace: String(localized: "新地點加成")
        }
    }

    var symbol: String {
        switch kind {
        case .firstOfLabel: "sparkles"
        case .night: "moon.stars.fill"
        case .rain: "cloud.rain.fill"
        case .newPlace: "map.fill"
        }
    }
}
