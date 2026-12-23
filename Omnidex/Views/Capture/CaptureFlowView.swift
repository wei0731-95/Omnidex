import SwiftUI
import SwiftData
import PhotosUI
import TipKit
import Lottie
import Pow
import ConfettiSwiftUI

/// 捕捉流程：相機 → 鑑定動畫 → 卡片揭曉
struct CaptureFlowView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var pipeline = CapturePipeline()
    @State private var camera = CameraController()

    var body: some View {
        ZStack {
            switch pipeline.stage {
            case .idle:
                CameraStageView(pipeline: pipeline, camera: camera, onClose: close, onPhoto: process)
                    .transition(.opacity)
            case .analyzing, .appraising, .drawing, .failed:
                AppraisalStageView(pipeline: pipeline, onRetry: { pipeline.reset() }, onClose: close, onBackground: sendToBackground)
                    .transition(.opacity.combined(with: .scale(scale: 1.04)))
            case .finished:
                if let draft = pipeline.draft {
                    RevealStageView(
                        monster: draft,
                        isArtPending: pipeline.isArtPending,
                        bonusItems: pipeline.bonusItems,
                        objectName: pipeline.objectName,
                        doctorComment: pipeline.doctorComment,
                        onAnother: { save(then: .another) },
                        onSave: { save(then: .close) }
                    )
                    .transition(.opacity)
                }
            }
        }
        .background(Theme.bgTop.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .statusBarHidden(pipeline.stage == .idle)
        .task {
            // AppModel 跟 App 一樣長命，直接抓著就好（畫面關掉後晚到的插圖也要靠它存檔）
            let model = app
            pipeline.onLateArt = { monster in model.lateArtArrived(for: monster) }
            pipeline.prepare()
            await camera.start()
        }
        .onDisappear {
            camera.stop()
            // 交給背景的鑑定還要用預先載入的模型，由 AppModel 收尾時再放掉
            if !pipeline.isInBackground { pipeline.teardown() }
        }
        .onChange(of: pipeline.stage) { _, stage in
            if stage == .idle { Task { await camera.start() } } else { camera.stop() }
        }
    }

    private enum After { case another, close }

    private func process(_ data: Data) {
        Task { await pipeline.run(photoData: data, existing: app.allMonsters()) }
    }

    private func save(then after: After) {
        guard let draft = pipeline.draft, let context = pipeline.captureContext else { return }
        app.didCapture(draft, context: context)
        Haptics.success()
        switch after {
        case .another:
            pipeline.reset()
        case .close:
            app.selectedTab = .dex
            dismiss()
        }
    }

    private func close() {
        camera.stop()
        dismiss()
    }

    /// 鑑定交給背景：畫面先關，完成後自動收進圖鑑
    private func sendToBackground() {
        guard pipeline.isWorking else { return }
        Haptics.soft()
        app.continueInBackground(pipeline)
        camera.stop()
        dismiss()
    }
}

// MARK: - 相機

private struct CameraStageView: View {
    let pipeline: CapturePipeline
    let camera: CameraController
    var onClose: () -> Void
    var onPhoto: (Data) -> Void

    @State private var pickerItem: PhotosPickerItem?
    @State private var shutterFlash = 0
    @State private var isCapturing = false
    private let tip = FirstCaptureTip()

    var body: some View {
        ZStack {
            if camera.isAvailable {
                CameraPreview(session: camera.session)
                    .ignoresSafeArea()
            } else {
                SceneBackdrop(imageName: "bg_capture", dim: 0.25)
                    .ignoresSafeArea()
            }

            // 上下的暗角，讓按鈕看得清楚
            VStack {
                LinearGradient(colors: [.black.opacity(0.65), .clear], startPoint: .top, endPoint: .bottom).frame(height: 180)
                Spacer()
                LinearGradient(colors: [.clear, .black.opacity(0.75)], startPoint: .top, endPoint: .bottom).frame(height: 260)
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)

            VStack(spacing: 0) {
                topBar
                Spacer()
                ZStack {
                    Viewfinder()
                        .frame(width: 290, height: 290)
                    if !camera.isAvailable && camera.status != .unknown {
                        noCameraCard
                    }
                }
                Text(camera.isAvailable ? "把物品放進框框裡" : "從相簿選一張物品的照片")
                    .font(AppFont.title(15))
                    .foregroundStyle(.white.opacity(0.9))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(Capsule().fill(.black.opacity(0.35)))
                    .padding(.top, 18)
                Spacer()
                bottomBar
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 16)

            FlashOverlay(trigger: shutterFlash)
        }
        .onChange(of: pickerItem) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self) {
                    tip.invalidate(reason: .actionPerformed)
                    onPhoto(data)
                }
                pickerItem = nil
            }
        }
    }

    private var topBar: some View {
        HStack(alignment: .top) {
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 42, height: 42)
                    .background(Circle().fill(.black.opacity(0.4)))
                    .overlay(Circle().strokeBorder(.white.opacity(0.2)))
            }
            .buttonStyle(PressableStyle(scale: 0.9))
            Spacer()
            VStack(alignment: .trailing, spacing: 6) {
                Text("捕捉物靈")
                    .font(AppFont.title(18))
                    .foregroundStyle(.white)
                HStack(spacing: 6) {
                    if pipeline.isNight {
                        ContextChip(icon: "moon.stars.fill", text: String(localized: "深夜 +8"), tint: Element.dark.color)
                    }
                    if let weather = pipeline.weather {
                        ContextChip(
                            icon: weather.symbol,
                            text: weather.isRaining ? String(localized: "雨天 +6") : String(localized: weather.displayName),
                            tint: weather.isRaining ? Element.water.color : Theme.textSecondary
                        )
                    }
                    if let place = pipeline.placeName {
                        ContextChip(icon: "mappin.and.ellipse", text: place, tint: Theme.gold)
                    }
                }
            }
        }
        .padding(.top, 8)
    }

    private var noCameraCard: some View {
        VStack(spacing: 8) {
            Image(systemName: camera.status == .denied ? "camera.badge.ellipsis" : "camera.metering.unknown")
                .font(.system(size: 30))
                .foregroundStyle(Theme.gold)
            Text(camera.status == .denied ? "需要相機權限才能拍照" : "這台裝置沒有相機")
                .font(AppFont.title(16))
                .foregroundStyle(.white)
            if camera.status == .denied {
                Button("打開設定") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }
                .buttonStyle(PillButtonStyle())
            }
        }
        .padding(20)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(.black.opacity(0.45)))
    }

    private var bottomBar: some View {
        HStack {
            PhotosPicker(selection: $pickerItem, matching: .images) {
                Image(systemName: "photo.on.rectangle.angled")
                    .font(.system(size: 21, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 56, height: 56)
                    .background(Circle().fill(.black.opacity(0.4)))
                    .overlay(Circle().strokeBorder(.white.opacity(0.25)))
            }
            .buttonStyle(PressableStyle(scale: 0.9))
            .accessibilityLabel("從相簿選照片")

            Spacer()

            Button {
                shoot()
            } label: {
                ShutterButtonLabel(isBusy: isCapturing, isEnabled: camera.isAvailable)
            }
            .buttonStyle(PressableStyle(scale: 0.9))
            .disabled(!camera.isAvailable || isCapturing)
            .accessibilityLabel("拍照")
            .popoverTip(tip, arrowEdge: .bottom)
            .tipImageStyle(Theme.gold)

            Spacer()

            Color.clear.frame(width: 56, height: 56)
        }
        .padding(.horizontal, 8)
    }

    private func shoot() {
        isCapturing = true
        Haptics.heavy()
        SoundFX.shared.play(.shutter)
        shutterFlash += 1
        tip.invalidate(reason: .actionPerformed)
        Task {
            let data = await camera.capture()
            isCapturing = false
            if let data { onPhoto(data) }
        }
    }
}

private struct ContextChip: View {
    var icon: String
    var text: String
    var tint: Color

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: icon).font(.system(size: 11, weight: .bold))
            Text(text).font(AppFont.title(12)).lineLimit(1)
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(Capsule().fill(.black.opacity(0.45)))
        .overlay(Capsule().strokeBorder(tint.opacity(0.4)))
        .frame(maxWidth: 150, alignment: .trailing)
    }
}

/// 金色取景框＋掃描線
struct Viewfinder: View {
    @State private var scan = false

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            ZStack {
                ForEach(0..<4, id: \.self) { corner in
                    CornerBracket()
                        .stroke(Theme.goldGradient, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
                        .frame(width: 46, height: 46)
                        .rotationEffect(.degrees(Double(corner) * 90))
                        .position(
                            x: corner == 0 || corner == 3 ? 23 : size.width - 23,
                            y: corner < 2 ? 23 : size.height - 23
                        )
                        .shadow(color: Theme.gold.opacity(0.7), radius: 6)
                }
                LinearGradient(colors: [.clear, Theme.goldLight.opacity(0.9), .clear], startPoint: .leading, endPoint: .trailing)
                    .frame(height: 2)
                    .shadow(color: Theme.gold, radius: 8)
                    .padding(.horizontal, 18)
                    .offset(y: scan ? size.height / 2 - 20 : -size.height / 2 + 20)
                Image(systemName: "plus")
                    .font(.system(size: 18, weight: .light))
                    .foregroundStyle(.white.opacity(0.6))
            }
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 2.2).repeatForever(autoreverses: true)) { scan = true }
        }
        .allowsHitTesting(false)
    }
}

/// 左上角形狀；旋轉後當其他三個角
struct CornerBracket: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + 10))
        path.addQuadCurve(to: CGPoint(x: rect.minX + 10, y: rect.minY), control: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        return path
    }
}

private struct ShutterButtonLabel: View {
    var isBusy: Bool
    var isEnabled: Bool
    @State private var spin = false

    var body: some View {
        ZStack {
            Circle()
                .strokeBorder(.white.opacity(isEnabled ? 0.95 : 0.4), lineWidth: 5)
                .frame(width: 86, height: 86)
            Circle()
                .trim(from: 0, to: 0.25)
                .stroke(Theme.goldLight, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .frame(width: 81, height: 81)
                .rotationEffect(.degrees(spin ? 360 : 0))
                .opacity(isBusy ? 1 : 0)
            Circle()
                .fill(isEnabled ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(Color.white.opacity(0.25)))
                .frame(width: 68, height: 68)
                .shadow(color: Theme.gold.opacity(isEnabled ? 0.7 : 0), radius: 14)
            Image(systemName: "sparkle")
                .font(.system(size: 24, weight: .bold))
                .foregroundStyle(Theme.ink.opacity(isEnabled ? 0.8 : 0.3))
        }
        .onAppear {
            withAnimation(.linear(duration: 0.8).repeatForever(autoreverses: false)) { spin = true }
        }
    }
}

// MARK: - 鑑定

private struct AppraisalStageView: View {
    let pipeline: CapturePipeline
    var onRetry: () -> Void
    var onClose: () -> Void
    var onBackground: () -> Void
    @State private var scanY: CGFloat = -1
    /// 鑑定開始的時間；超過幾秒就把「背景鑑定」按鈕提示得更明顯
    @State private var startedAt = Date.now

    private var failure: String? {
        if case .failed(let message) = pipeline.stage { return message }
        return nil
    }

    private var doctorLine: String {
        if let failure { return failure }
        switch pipeline.stage {
        case .analyzing: return String(localized: "唔……讓我仔細瞧瞧這是什麼……")
        case .appraising:
            if !pipeline.liveName.isEmpty {
                return String(localized: "牠的名字是……「\(pipeline.liveName)」！")
            }
            return pipeline.objectName.isEmpty
                ? String(localized: "感受到靈氣了！正在推算屬性與稀有度……")
                : String(localized: "是「\(pipeline.objectName)」的靈氣！正在推算屬性與稀有度……")
        case .drawing: return String(localized: "牠快要現形了，替牠畫一張肖像！")
        default: return ""
        }
    }

    var body: some View {
        ZStack {
            // 背景用預先模糊好的小圖（不在畫面上即時模糊整張照片）
            if let backdrop = pipeline.backdrop {
                GeometryReader { proxy in
                    Image(uiImage: backdrop)
                        .resizable()
                        .interpolation(.medium)
                        .scaledToFill()
                        .frame(width: proxy.size.width, height: proxy.size.height)
                        .clipped()
                        .overlay(Theme.bgTop.opacity(0.72))
                }
                .ignoresSafeArea()
                .transition(.opacity)
            }
            StarfieldBackground(showsMotes: false).opacity(0.5).ignoresSafeArea()

            VStack(spacing: 22) {
                HStack {
                    if failure != nil {
                        CircleIconButton(systemName: "xmark", size: 40, action: onClose)
                    }
                    Spacer()
                }
                .frame(height: 40)

                VStack(spacing: 4) {
                    Text(verbatim: "APPRAISAL")
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                        .tracking(5)
                        .foregroundStyle(Theme.goldGradient)
                    Text(failure == nil ? "鑑定中" : "鑑定失敗")
                        .font(AppFont.display(30))
                        .foregroundStyle(Theme.textPrimary)
                }

                ZStack {
                    LottieView(animation: .named("appraisal_circle"))
                        .resizable()
                        .looping()
                        .frame(width: 320, height: 320)
                        .opacity(failure == nil ? 1 : 0.3)
                    if failure == nil {
                        ConvergeParticles(color: Theme.gold, birthRate: pipeline.stage == .drawing ? 70 : 35)
                            .frame(width: 340, height: 340)
                    }
                    subject
                }
                .frame(height: 330)

                stageList
                    .padding(.horizontal, 30)

                Spacer(minLength: 0)

                DoctorBubble(text: doctorLine)
                    .padding(.horizontal, 20)

                if failure != nil {
                    Button("再拍一次", action: onRetry)
                        .buttonStyle(GoldButtonStyle())
                        .padding(.horizontal, 24)
                } else {
                    backgroundButton
                }
            }
            .padding(.vertical, 12)
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) { scanY = 1 }
        }
    }

    /// 不想等就先關掉畫面，鑑定在背景繼續跑
    private var backgroundButton: some View {
        TimelineView(.periodic(from: startedAt, by: 1)) { context in
            let waited = context.date.timeIntervalSince(startedAt)
            VStack(spacing: 6) {
                Button(action: onBackground) {
                    Label("背景鑑定，先去逛逛", systemImage: "arrow.down.right.and.arrow.up.left")
                }
                .buttonStyle(GhostButtonStyle())
                if waited >= 6 {
                    Text("博士還在想……關掉畫面也會繼續，好了會通知你。")
                        .font(AppFont.ui(12))
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.center)
                        .transition(.opacity)
                }
            }
            .animation(.smooth, value: waited >= 6)
        }
        .padding(.horizontal, 24)
    }

    @ViewBuilder
    private var subject: some View {
        if let cutout = pipeline.cutout {
            Image(uiImage: cutout)
                .resizable()
                .scaledToFit()
                .frame(width: 180, height: 180)
                .shadow(color: Theme.gold.opacity(0.9), radius: 18)
                .brightness(pipeline.stage == .drawing ? 0.25 : 0)
                .changeEffect(.glow(color: Theme.goldLight, radius: 30), value: pipeline.stage)
                .transition(.movingParts.glare(angle: .degrees(20)))
        } else if let photo = pipeline.photo {
            Image(uiImage: photo)
                .resizable()
                .scaledToFill()
                .frame(width: 170, height: 170)
                .clipShape(Circle())
                .overlay(Circle().strokeBorder(Theme.goldGradient, lineWidth: 3))
                .overlay {
                    // 掃描線
                    LinearGradient(colors: [.clear, Theme.goldLight.opacity(0.8), .clear], startPoint: .top, endPoint: .bottom)
                        .frame(height: 40)
                        .offset(y: scanY * 70)
                        .blendMode(.plusLighter)
                        .clipShape(Circle())
                        .opacity(failure == nil ? 1 : 0)
                }
                .shadow(color: Theme.gold.opacity(0.5), radius: 20)
                .grayscale(failure == nil ? 0 : 0.8)
        }
    }

    private var stageList: some View {
        let steps: [(Int, LocalizedStringKey, String)] = [
            (1, "辨識物品", "viewfinder"),
            (2, "鑑定屬性與稀有度", "sparkle.magnifyingglass"),
            (3, "喚醒物靈", "wand.and.stars"),
        ]
        let current = pipeline.stage.step
        return VStack(spacing: 10) {
            ForEach(steps, id: \.0) { step in
                let isDone = current > step.0
                let isActive = current == step.0 && failure == nil
                HStack(spacing: 12) {
                    ZStack {
                        Circle()
                            .fill(isDone ? Theme.success.opacity(0.2) : isActive ? Theme.gold.opacity(0.2) : Color.white.opacity(0.05))
                            .frame(width: 30, height: 30)
                        if isDone {
                            Image(systemName: "checkmark")
                                .font(.system(size: 13, weight: .heavy))
                                .foregroundStyle(Theme.success)
                                .transition(.movingParts.pop(Theme.success))
                        } else if isActive {
                            ProgressView().controlSize(.small).tint(Theme.gold)
                        } else {
                            Image(systemName: step.2)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(Theme.textTertiary)
                        }
                    }
                    Text(step.1)
                        .font(AppFont.title(15))
                        .foregroundStyle(isDone || isActive ? Theme.textPrimary : Theme.textTertiary)
                    Spacer()
                }
                .animation(.spring(duration: 0.4), value: current)
            }
        }
        .padding(16)
        .glassCard(cornerRadius: 20)
    }
}

// MARK: - 揭曉

private struct RevealStageView: View {
    let monster: Monster
    var isArtPending = false
    let bonusItems: [RarityEngine.BonusItem]
    let objectName: String
    let doctorComment: String
    var onAnother: () -> Void
    var onSave: () -> Void

    @State private var angle: Double = 0
    @State private var cardIn = false
    @State private var anticipation = false
    @State private var shake = 0
    @State private var revealed = false
    @State private var visibleBonuses = 0
    @State private var showDoctor = false
    @State private var flash = 0
    @State private var burst = 0
    @State private var confetti = 0

    private var rarity: Rarity { monster.rarity }

    private var headline: String {
        let base: String = switch rarity {
        case .common: String(localized: "喚醒了一隻物靈！")
        case .rare: String(localized: "稀有物靈！")
        case .epic: String(localized: "史詩級物靈現身！")
        case .legendary: String(localized: "傳說降臨！！")
        }
        return monster.isShiny ? String(localized: "✦ 閃光 ✦ ") + base : base
    }

    var body: some View {
        ZStack {
            SceneBackdrop(imageName: "bg_capture", dim: 0.55)
                .ignoresSafeArea()
            RadialGradient(colors: [rarity.color.opacity(revealed ? 0.4 : 0.15), .clear], center: .init(x: 0.5, y: 0.35), startRadius: 10, endRadius: 420)
                .ignoresSafeArea()
                .animation(.easeOut(duration: 0.8), value: revealed)

            if revealed && rarity >= .epic {
                GeometryReader { proxy in
                    LightRays(color: rarity == .legendary ? Theme.goldLight : rarity.color)
                        .frame(width: 900, height: 900)
                        .position(x: proxy.size.width / 2, y: 330)
                }
                .opacity(rarity == .legendary ? 0.8 : 0.45)
                .transition(.opacity)
                .allowsHitTesting(false)
            }

            ScrollView {
                VStack(spacing: 16) {
                    Text(revealed ? headline : String(localized: "物靈現身中……"))
                        .font(AppFont.display(rarity == .legendary && revealed ? 30 : 26))
                        .foregroundStyle(revealed && rarity >= .epic ? AnyShapeStyle(LinearGradient(colors: rarity.gradientColors, startPoint: .leading, endPoint: .trailing)) : AnyShapeStyle(Theme.textPrimary))
                        .shadow(color: rarity.color.opacity(revealed ? 0.6 : 0), radius: 12)
                        .contentTransition(.opacity)
                        .padding(.top, 14)

                    FlipContainer(angle: angle) {
                        MonsterCardView(monster: monster, showsFlipTip: false)
                            .hidden()
                            .overlay { cardBack }
                    } back: {
                        MonsterCardView(monster: monster, showsFlipTip: false)
                    }
                    .scaleEffect(cardIn ? 1 : 0.55)
                    .opacity(cardIn ? 1 : 0)
                    .changeEffect(.shake(rate: .fast), value: shake)
                    .padding(.horizontal, 6)

                    if revealed && isArtPending {
                        HStack(spacing: 8) {
                            ProgressView().controlSize(.small).tint(Theme.gold)
                            Text("博士還在替牠畫肖像，畫好會自動換上")
                                .font(AppFont.ui(13))
                                .foregroundStyle(Theme.textSecondary)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(Color.black.opacity(0.35)))
                        .transition(.opacity)
                    }

                    if revealed {
                        VStack(spacing: 8) {
                            ForEach(Array(bonusItems.enumerated()), id: \.offset) { index, item in
                                if index < visibleBonuses {
                                    bonusRow(item)
                                        .transition(.movingParts.move(edge: .leading).combined(with: .opacity))
                                }
                            }
                        }
                        if showDoctor && !doctorComment.isEmpty {
                            DoctorBubble(text: doctorComment)
                                .transition(.opacity.combined(with: .move(edge: .bottom)))
                        }
                    }

                    if showDoctor {
                        HStack(spacing: 12) {
                            Button(action: onAnother) {
                                Label("再拍一隻", systemImage: "camera.fill")
                            }
                            .buttonStyle(GhostButtonStyle())
                            Button(action: onSave) {
                                Label("收入圖鑑", systemImage: "books.vertical.fill")
                            }
                            .buttonStyle(GoldButtonStyle())
                        }
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                    }
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 30)
            }
            .scrollIndicators(.hidden)

            GeometryReader { proxy in
                BurstParticles(color: rarity == .common ? Theme.goldLight : rarity.color, trigger: burst)
                    .frame(width: 420, height: 420)
                    .position(x: proxy.size.width / 2, y: 330)
            }
            .allowsHitTesting(false)
            FlashOverlay(trigger: flash, color: rarity == .legendary ? Theme.goldLight : .white)
        }
        .confettiCannon(
            trigger: $confetti, num: rarity == .legendary ? 120 : 50,
            colors: rarity.gradientColors + [.white],
            confettiSize: 10, rainHeight: 800, radius: 420,
            repetitions: rarity == .legendary ? 2 : 0, repetitionInterval: 0.7
        )
        .task { await runReveal() }
    }

    private var cardBack: some View {
        ZStack {
            CardBackPattern()
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(RadialGradient(colors: [rarity.color.opacity(anticipation ? 0.55 : 0), .clear], center: .center, startRadius: 0, endRadius: 260))
                .blendMode(.plusLighter)
        }
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(LinearGradient(colors: anticipation ? rarity.gradientColors : [Theme.gold, Theme.goldDeep], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 3)
        )
        .shadow(color: (anticipation ? rarity.color : Theme.gold).opacity(0.6), radius: anticipation ? 30 : 12)
    }

    private func bonusRow(_ item: RarityEngine.BonusItem) -> some View {
        HStack(spacing: 10) {
            Image(systemName: item.symbol)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Theme.ink)
                .frame(width: 30, height: 30)
                .background(Circle().fill(Theme.goldGradient))
            Text(item.title(objectName: objectName.isEmpty ? monster.displaySourceName : objectName))
                .font(AppFont.title(15))
                .foregroundStyle(Theme.textPrimary)
            Spacer()
            Text(verbatim: "+\(item.points)")
                .font(AppFont.number(17))
                .foregroundStyle(Theme.goldGradient)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .glassCard(cornerRadius: 16, border: [Theme.gold.opacity(0.6), Theme.gold.opacity(0.15), Theme.gold.opacity(0.4)])
    }

    private func runReveal() async {
        SoundFX.shared.play(.reveal)
        withAnimation(.spring(duration: 0.7, bounce: 0.35)) { cardIn = true }
        try? await Task.sleep(for: .seconds(0.7))

        // 蓄力：稀有度越高越激烈
        withAnimation(.easeInOut(duration: 0.6)) { anticipation = true }
        let pulses = rarity == .legendary ? 3 : rarity == .epic ? 2 : rarity == .rare ? 1 : 0
        for _ in 0..<pulses {
            shake += 1
            Haptics.rigid()
            try? await Task.sleep(for: .seconds(0.45))
        }
        try? await Task.sleep(for: .seconds(0.3))

        // 翻面
        withAnimation(.spring(duration: 0.85, bounce: 0.25)) { angle = 180 }
        try? await Task.sleep(for: .seconds(0.3))
        flash += 1
        burst += 1
        switch rarity {
        case .legendary:
            SoundFX.shared.play(.legendary)
            Haptics.legendary()
        case .epic:
            SoundFX.shared.play(.rareReveal)
            Haptics.success()
        case .rare:
            SoundFX.shared.play(.rareReveal)
            Haptics.success()
        case .common:
            SoundFX.shared.play(.flip)
            Haptics.soft()
        }
        withAnimation(.easeOut(duration: 0.5)) { revealed = true }
        if rarity >= .epic || monster.isShiny { confetti += 1 }

        try? await Task.sleep(for: .seconds(0.5))
        for index in bonusItems.indices {
            withAnimation(.spring(duration: 0.45, bounce: 0.3)) { visibleBonuses = index + 1 }
            Haptics.tap()
            try? await Task.sleep(for: .seconds(0.3))
        }
        withAnimation(.spring(duration: 0.5)) { showDoctor = true }
    }
}
