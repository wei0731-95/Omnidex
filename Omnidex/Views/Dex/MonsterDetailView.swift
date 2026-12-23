import SwiftUI
import SwiftData
import Pow
import ConfettiSwiftUI

// MARK: - 物靈詳細頁

struct MonsterDetailView: View {
    let monster: Monster
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var showGift = false
    @State private var showEvolve = false
    @State private var partnerBounce = 0
    @State private var showShare = false
    @State private var candyFed = 0
    @State private var levelUp: LevelUpEvent?

    var body: some View {
        let isPartner = app.trainer.partnerID == monster.monsterID
        let partners = app.evolutionPartners(for: monster)
        ScrollView {
            VStack(spacing: 18) {
                MonsterCardView(monster: monster)
                    .padding(.horizontal, 4)

                ArtPickerPanel(monster: monster)
                    .entrance(3)

                growthPanel
                    .entrance(4)

                HStack(spacing: 12) {
                    Button {
                        app.setPartner(monster)
                        partnerBounce += 1
                        Haptics.success()
                    } label: {
                        Label(isPartner ? "今日夥伴" : "設為夥伴", systemImage: isPartner ? "heart.fill" : "heart")
                    }
                    .buttonStyle(GhostButtonStyle(height: 50, tint: isPartner ? Element.fire.color : Theme.textPrimary))
                    .changeEffect(.spray(origin: UnitPoint(x: 0.25, y: 0.5)) {
                        Image(systemName: "heart.fill").foregroundStyle(Element.fire.color)
                    }, value: partnerBounce)
                    .disabled(isPartner)

                    Button {
                        showGift = true
                    } label: {
                        Label("送給好友", systemImage: "gift.fill")
                    }
                    .buttonStyle(GhostButtonStyle(height: 50))
                }
                .entrance(5)

                evolutionPanel(partners: partners)
                    .entrance(6)
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 40)
        }
        .clearNavigationBackground()
        // 從小卡放大進來時需要不透明的底，不然會看到後面的圖鑑
        .background { DetailBackdrop(element: monster.element) }
        .levelUpOverlay($levelUp)
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden()
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(Theme.textPrimary)
                }
            }
            ToolbarItem(placement: .principal) {
                Text(monster.name)
                    .font(AppFont.title(17))
                    .foregroundStyle(Theme.textPrimary)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    Haptics.tap()
                    showShare = true
                } label: {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Theme.textPrimary)
                }
                .accessibilityLabel(Text("分享卡片"))
            }
        }
        .sheet(isPresented: $showShare) {
            ShareCardSheet(monster: monster)
                .presentationDetents([.large])
                .themedSheetBackground()
        }
        .sheet(isPresented: $showGift) {
            GiftSheet(monsterID: monster.monsterID) {
                let id = monster.monsterID
                showGift = false
                dismiss()
                Task {
                    try? await Task.sleep(for: .seconds(0.8))
                    app.removeMonster(id: id)
                }
            }
            .presentationDetents([.medium, .large])
            .themedSheetBackground()
        }
        .fullScreenCover(isPresented: $showEvolve) {
            EvolutionView(monster: monster)
        }
    }

    private var growthPanel: some View {
        let need = Progression.expToNext(level: monster.level)
        let fraction = monster.level >= Progression.maxLevel ? 1 : Double(monster.exp) / Double(need)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("成長").font(AppFont.title(17)).foregroundStyle(Theme.textPrimary)
                Spacer()
                Text("戰力").font(AppFont.ui(13)).foregroundStyle(Theme.textSecondary)
                CountUp(value: monster.power, delay: 0.25)
                    .font(AppFont.number(22))
                    .foregroundStyle(Theme.goldGradient)
            }
            HStack(spacing: 10) {
                Text(verbatim: "Lv \(monster.level)")
                    .font(AppFont.number(15, weight: .bold))
                    .foregroundStyle(Theme.textPrimary)
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.08))
                        GrowingProgress(value: fraction, delay: 0.3) { shown in
                            Capsule()
                                .fill(LinearGradient(colors: [monster.element.color.opacity(0.7), monster.element.color], startPoint: .leading, endPoint: .trailing))
                                .frame(width: max(8, proxy.size.width * max(0, min(1, shown))))
                                .shadow(color: monster.element.color.opacity(0.6), radius: 6)
                        }
                    }
                }
                .frame(height: 10)
                Text(verbatim: monster.level >= Progression.maxLevel ? "MAX" : "\(monster.exp)/\(need)")
                    .font(AppFont.number(12, weight: .semibold))
                    .foregroundStyle(Theme.textSecondary)
            }
            HStack(spacing: 10) {
                Text("好感度").font(AppFont.ui(13)).foregroundStyle(Theme.textSecondary)
                BondHearts(points: app.bondPoints(of: monster), size: 14)
                Spacer(minLength: 0)
                Text(Bond.title(level: app.bondLevel(of: monster)))
                    .font(AppFont.title(13))
                    .foregroundStyle(Color(hex: 0xFFB3DA))
            }
            candyRow
        }
        .padding(16)
        .glassCard()
    }

    /// 餵經驗糖果
    private var candyRow: some View {
        let candies = app.trainer.candies
        let isMax = monster.level >= Progression.maxLevel
        return HStack(spacing: 10) {
            CandyIcon(size: 22)
            VStack(alignment: .leading, spacing: 1) {
                Text("經驗糖果 ×\(candies)")
                    .font(AppFont.title(14))
                    .foregroundStyle(Theme.textPrimary)
                    .contentTransition(.numericText())
                Text(candies > 0 ? "一顆 +\(ExpCandy.exp) EXP" : "簽到、成就、挑戰塔可以拿到糖果")
                    .font(AppFont.ui(11))
                    .foregroundStyle(Theme.textTertiary)
            }
            Spacer(minLength: 0)
            Button {
                let level = monster.level, power = monster.power
                guard let gained = withAnimation(.spring(duration: 0.45), { app.useCandy(on: monster) }) else { return }
                Haptics.impact(.light)
                candyFed += 1
                if gained > 0 {
                    levelUp = LevelUpEvent(monster: monster, fromLevel: level, toLevel: monster.level, fromPower: power, toPower: monster.power)
                }
            } label: {
                Text(isMax ? "已滿級" : "餵一顆")
            }
            .buttonStyle(PillButtonStyle())
            .disabled(candies == 0 || isMax)
            .changeEffect(.rise(origin: UnitPoint(x: 0.5, y: 0)) {
                Text(verbatim: "+\(ExpCandy.exp)").font(AppFont.number(14)).foregroundStyle(Theme.goldLight)
            }, value: candyFed)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.04)))
    }

    @ViewBuilder
    private func evolutionPanel(partners: [Monster]) -> some View {
        let stage = monster.evolutionStage
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("進化", systemImage: "sparkles")
                    .font(AppFont.title(17))
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                EvolutionStars(stage: stage).scaleEffect(1.5)
            }
            if stage >= Progression.maxEvolutionStage {
                Text("已經是最終型態了！")
                    .font(AppFont.story(15))
                    .foregroundStyle(Theme.textSecondary)
            } else {
                let have = partners.count
                Text("吸收 2 隻同樣來自「\(monster.displaySourceName)」的物靈，就能進化成更強的型態。")
                    .font(AppFont.story(15))
                    .foregroundStyle(Theme.textSecondary)
                HStack(spacing: 8) {
                    ForEach(0..<Progression.evolutionCost, id: \.self) { index in
                        ZStack {
                            Circle()
                                .fill(index < have ? monster.element.color.opacity(0.25) : Color.white.opacity(0.05))
                            Circle()
                                .strokeBorder(index < have ? monster.element.color : Theme.border, style: StrokeStyle(lineWidth: 1.5, dash: index < have ? [] : [4, 3]))
                            if index < have {
                                // 顯示會被吸收的那隻物靈
                                MonsterArtView(monster: partners[index])
                                    .padding(5)
                                    .clipShape(Circle())
                            } else {
                                Image(systemName: "plus")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundStyle(Theme.textTertiary)
                            }
                        }
                        .frame(width: 44, height: 44)
                    }
                    Text(verbatim: "\(min(have, Progression.evolutionCost))/\(Progression.evolutionCost)")
                        .font(AppFont.number(15, weight: .bold))
                        .foregroundStyle(Theme.textSecondary)
                    Spacer()
                    Button {
                        showEvolve = true
                    } label: {
                        Label("進化", systemImage: "sparkles")
                    }
                    .buttonStyle(PillButtonStyle(filled: true))
                    .disabled(!app.canEvolve(monster))
                    .opacity(app.canEvolve(monster) ? 1 : 0.4)
                }
            }
        }
        .padding(16)
        .glassCard(border: app.canEvolve(monster) ? [Theme.goldLight, Theme.gold.opacity(0.4), Theme.goldDeep.opacity(0.6)] : nil)
    }
}

/// 詳細頁的背景：元素色的光從上面打下來，紋章在後面慢慢轉
private struct DetailBackdrop: View {
    let element: Element
    @State private var spin = false

    var body: some View {
        ZStack {
            LinearGradient(colors: [element.deepColor.mix(with: Theme.bgTop, by: 0.35), Theme.bgTop, Theme.bgBottom], startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [element.color.opacity(0.3), .clear], center: UnitPoint(x: 0.5, y: 0.12), startRadius: 10, endRadius: 420)
            MagicCircleOutline()
                .stroke(element.color.opacity(0.14), lineWidth: 1.2)
                .frame(width: 560, height: 560)
                .rotationEffect(.degrees(spin ? 360 : 0))
                .offset(y: -150)
            if !Motion.isReduced { AmbientMotes().opacity(0.6) }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .onAppear {
            guard !Motion.isReduced else { return }
            withAnimation(.linear(duration: 90).repeatForever(autoreverses: false)) { spin = true }
        }
    }
}

/// 兩圈圓、中間兩個交疊的三角形
private struct MagicCircleOutline: Shape {
    func path(in rect: CGRect) -> Path {
        let c = CGPoint(x: rect.midX, y: rect.midY), r = min(rect.width, rect.height) / 2
        var path = Path()
        for scale in [1.0, 0.93, 0.5] {
            path.addEllipse(in: CGRect(x: c.x - r * scale, y: c.y - r * scale, width: r * 2 * scale, height: r * 2 * scale))
        }
        for turn in 0..<2 {
            for corner in 0...3 {
                let a = Double(turn) * .pi / 3 + Double(corner) * .pi * 2 / 3 - .pi / 2
                let p = CGPoint(x: c.x + cos(a) * r * 0.93, y: c.y + sin(a) * r * 0.93)
                if corner == 0 { path.move(to: p) } else { path.addLine(to: p) }
            }
        }
        return path
    }
}

// MARK: - 進化儀式

struct EvolutionView: View {
    let monster: Monster
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    enum Stage { case choose, ritual, reveal }

    @State private var stage: Stage = .choose
    @State private var candidates: [MonsterPreview] = []
    @State private var selected: [String] = []
    @State private var before: MonsterPreview?
    @State private var absorbProgress: Double = 0
    @State private var coreGlow: Double = 0
    @State private var flash = 0
    @State private var burst = 0
    @State private var confetti = 0
    @State private var showCard = false

    var body: some View {
        ZStack {
            StarfieldBackground(showsMotes: false)
            RadialGradient(colors: [monster.element.color.opacity(0.25), .clear], center: .center, startRadius: 10, endRadius: 420)
                .ignoresSafeArea()

            switch stage {
            case .choose: chooseView.transition(.opacity)
            case .ritual: ritualView.transition(.opacity)
            case .reveal: revealView.transition(.opacity)
            }

            // 特效放在 overlay，不參與排版（小螢幕也不會被撐寬）
            Color.clear
                .overlay {
                    BurstParticles(color: monster.element.color, trigger: burst)
                        .frame(width: 400, height: 400)
                }
                .allowsHitTesting(false)
            FlashOverlay(trigger: flash)
        }
        .confettiCannon(
            trigger: $confetti, num: 60,
            colors: [Theme.gold, Theme.goldLight, monster.element.color, .white],
            confettiSize: 9, rainHeight: 700, radius: 380
        )
        .onAppear {
            before = MonsterPreview(monster)
            candidates = app.evolutionPartners(for: monster).map(MonsterPreview.init)
            selected = Array(candidates.prefix(Progression.evolutionCost).map(\.id))
        }
    }

    // 1. 選素材
    private var chooseView: some View {
        VStack(spacing: 18) {
            HStack {
                CircleIconButton(systemName: "xmark", size: 40) { dismiss() }
                Spacer()
            }
            VStack(spacing: 4) {
                Text(verbatim: "EVOLUTION")
                    .font(.system(size: 13, weight: .heavy, design: .rounded))
                    .tracking(5)
                    .foregroundStyle(Theme.goldGradient)
                Text("進化儀式")
                    .font(AppFont.display(32))
                    .foregroundStyle(Theme.textPrimary)
            }

            ZStack {
                MagicCircle(color: monster.element.color, speed: 0.6)
                    .frame(width: 250, height: 250)
                    .opacity(0.7)
                if let before {
                    MonsterArtView(preview: before, floating: true)
                        .frame(width: 150, height: 150)
                }
            }
            .frame(height: 250)

            Text("選擇 2 隻要被吸收的同類物靈")
                .font(AppFont.title(16))
                .foregroundStyle(Theme.textPrimary)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(candidates) { candidate in
                        let isOn = selected.contains(candidate.id)
                        Button {
                            Haptics.selection()
                            withAnimation(.spring(duration: 0.3)) {
                                if isOn {
                                    selected.removeAll { $0 == candidate.id }
                                } else {
                                    selected.append(candidate.id)
                                    if selected.count > Progression.evolutionCost { selected.removeFirst() }
                                }
                            }
                        } label: {
                            VStack(spacing: 6) {
                                ZStack(alignment: .topTrailing) {
                                    ElementStage(element: candidate.element, intensity: 0.6)
                                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                                    MonsterArtView(preview: candidate)
                                        .padding(12)
                                    Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                                        .font(.system(size: 20, weight: .bold))
                                        .foregroundStyle(isOn ? Theme.gold : Theme.textTertiary)
                                        .background(Circle().fill(Theme.ink.opacity(0.6)))
                                        .padding(6)
                                }
                                .frame(width: 96, height: 96)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .strokeBorder(isOn ? Theme.gold : Theme.border, lineWidth: isOn ? 2 : 1)
                                )
                                Text(candidate.name).font(AppFont.title(13)).foregroundStyle(Theme.textPrimary).lineLimit(1)
                                Text(verbatim: "Lv \(candidate.level)").font(AppFont.number(11, weight: .semibold)).foregroundStyle(Theme.textSecondary)
                            }
                            .frame(width: 100)
                        }
                        .buttonStyle(PressableStyle())
                    }
                }
                .padding(.horizontal, 24)
            }
            // 候選不多時置中，多了才可以左右滑
            .defaultScrollAnchor(.center, for: .alignment)
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)

            Spacer(minLength: 0)

            Label("被吸收的物靈會消失，牠們的經驗值會傳給主角。", systemImage: "exclamationmark.triangle.fill")
                .font(AppFont.ui(13))
                .foregroundStyle(Theme.textSecondary)

            Button {
                startRitual()
            } label: {
                Label("開始進化", systemImage: "sparkles")
            }
            .buttonStyle(GoldButtonStyle())
            .disabled(selected.count < Progression.evolutionCost)
            .padding(.horizontal, 24)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }

    // 2. 儀式動畫
    private var ritualView: some View {
        let absorbed = candidates.filter { selected.contains($0.id) }
        return GeometryReader { proxy in
            let center = CGPoint(x: proxy.size.width / 2, y: proxy.size.height * 0.45)
            ZStack {
                MagicCircle(color: monster.element.color, speed: 2.5)
                    .frame(width: 330, height: 330)
                    .position(center)
                ConvergeParticles(color: monster.element.color, birthRate: 60)
                    .frame(width: 380, height: 380)
                    .position(center)
                GlowPulse(color: monster.element.color)
                    .frame(width: 300, height: 300)
                    .position(center)

                ForEach(Array(absorbed.enumerated()), id: \.element.id) { index, item in
                    let side: CGFloat = index == 0 ? -1 : 1
                    let start = CGPoint(x: center.x + side * proxy.size.width * 0.34, y: center.y + 170)
                    MonsterArtView(preview: item)
                        .frame(width: 92, height: 92)
                        .brightness(absorbProgress * 0.8)
                        .scaleEffect(1 - absorbProgress * 0.85)
                        .opacity(1 - max(0, absorbProgress - 0.75) * 4)
                        .position(
                            x: start.x + (center.x - start.x) * absorbProgress,
                            y: start.y + (center.y - start.y) * absorbProgress - sin(absorbProgress * .pi) * 80
                        )
                }

                if let before {
                    MonsterArtView(preview: before)
                        .frame(width: 170, height: 170)
                        .brightness(coreGlow)
                        .shadow(color: .white.opacity(coreGlow), radius: 30 * coreGlow)
                        .scaleEffect(1 + coreGlow * 0.15)
                        .position(center)
                        .changeEffect(.shake(rate: .fast), value: Int(coreGlow * 10))
                }

                Text("進化中…")
                    .font(AppFont.title(20))
                    .foregroundStyle(Theme.textPrimary)
                    .position(x: center.x, y: proxy.size.height * 0.85)
                    .opacity(0.8)
            }
        }
    }

    // 3. 揭曉：標題在上、卡片、數值變化；「太棒了」固定在底部
    private var revealView: some View {
        ScrollView {
            VStack(spacing: 18) {
                if let before {
                    VStack(spacing: 4) {
                        Text("「\(before.name)」進化成了")
                            .font(AppFont.story(17))
                            .foregroundStyle(Theme.textSecondary)
                        Text(monster.name)
                            .font(AppFont.display(30))
                            .foregroundStyle(Theme.goldGradient)
                    }
                    .padding(.top, 8)
                }

                ZStack {
                    // 先用隱形的卡片佔好位置，揭曉動畫時版面不會跳
                    MonsterCardView(monster: monster, showsFlipTip: false).hidden()
                    if showCard {
                        MonsterCardView(monster: monster, showsFlipTip: false)
                            .transition(.movingParts.glare(angle: .degrees(30)))
                    }
                }
                .background {
                    LightRays(color: monster.element.color)
                        .frame(width: 600, height: 600)
                        .opacity(0.6)
                        .allowsHitTesting(false)
                }

                if let before {
                    statDiff(before: before.stats, after: monster.stats)
                }
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 16)
        }
        .scrollIndicators(.hidden)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button("太棒了！") { dismiss() }
                .buttonStyle(GoldButtonStyle())
                .padding(.horizontal, 42)
                .padding(.top, 18)
                .padding(.bottom, 6)
                .background {
                    LinearGradient(colors: [Theme.background.opacity(0), Theme.background.opacity(0.92)], startPoint: .top, endPoint: .center)
                        .ignoresSafeArea()
                }
        }
    }

    private func statDiff(before: MonsterStats, after: MonsterStats) -> some View {
        let rows: [(LocalizedStringKey, Int, Int)] = [
            ("體力", before.hp, after.hp), ("攻擊", before.attack, after.attack),
            ("防禦", before.defense, after.defense), ("速度", before.speed, after.speed)
        ]
        return VStack(spacing: 8) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack {
                    Text(row.0).font(AppFont.ui(15)).foregroundStyle(Theme.textSecondary)
                    Spacer()
                    Text(verbatim: "\(row.1)").font(AppFont.number(15, weight: .semibold)).foregroundStyle(Theme.textTertiary)
                    Image(systemName: "arrow.right").font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.textTertiary)
                    Text(verbatim: "\(row.2)").font(AppFont.number(17)).foregroundStyle(Theme.textPrimary)
                    Text(verbatim: "+\(row.2 - row.1)").font(AppFont.number(13, weight: .bold)).foregroundStyle(Theme.success)
                        .frame(width: 44, alignment: .trailing)
                }
            }
        }
        .padding(16)
        .glassCard()
    }

    private func startRitual() {
        let absorbed = selected.compactMap { app.monster(id: $0) }
        guard absorbed.count >= Progression.evolutionCost else { return }
        Haptics.heavy()
        SoundFX.shared.play(.scan)
        withAnimation(.easeInOut(duration: 0.5)) { stage = .ritual }

        Task {
            // 生成與動畫同時進行，至少跑完動畫
            // 用同在主執行緒的 Task，不把 SwiftData 物件帶離主執行緒
            let evolveTask = Task { await app.evolve(monster, absorbing: absorbed) }
            try? await Task.sleep(for: .seconds(0.5))
            withAnimation(.easeInOut(duration: 2.2)) { absorbProgress = 1 }
            for step in 1...10 {
                try? await Task.sleep(for: .seconds(0.22))
                withAnimation(.easeIn(duration: 0.22)) { coreGlow = Double(step) / 10 }
                if step % 3 == 0 { Haptics.rigid() }
            }
            let success = await evolveTask.value
            guard success else {
                dismiss()
                return
            }
            flash += 1
            burst += 1
            Haptics.legendary()
            SoundFX.shared.play(.legendary)
            withAnimation(.easeOut(duration: 0.4)) { stage = .reveal }
            try? await Task.sleep(for: .seconds(0.3))
            withAnimation(.spring(duration: 0.8, bounce: 0.3)) { showCard = true }
            confetti += 1
        }
    }
}

// MARK: - 送卡

struct GiftSheet: View {
    let monsterID: String
    var onSent: () -> Void
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Friend.name) private var friends: [Friend]
    @State private var preview: MonsterPreview?
    @State private var confirmFriend: Friend?
    @State private var sendingTo: String?
    @State private var errorText: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                if let preview {
                    ZStack {
                        ElementStage(element: preview.element, intensity: 0.7)
                        MonsterArtView(preview: preview).padding(8)
                    }
                    .frame(width: 64, height: 64)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("送出「\(preview.name)」").font(AppFont.title(19)).foregroundStyle(Theme.textPrimary)
                        Text("送出後這隻物靈會從你的圖鑑移到好友那裡。")
                            .font(AppFont.ui(13))
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
                Spacer()
            }

            if !app.cloud.isSignedIn {
                notice(icon: "icloud.slash", text: String(localized: "離線模式無法送卡。登入帳號後就能和好友交換物靈。"))
            } else if friends.isEmpty {
                notice(icon: "person.2.badge.plus", text: String(localized: "還沒有好友。到「我的」輸入好友碼加好友吧！"))
            } else {
                ScrollView {
                    VStack(spacing: 10) {
                        ForEach(friends) { friend in
                            HStack(spacing: 12) {
                                InitialAvatar(text: friend.name, color: .avatar(for: friend.uid), size: 44, imageName: InitialAvatar.trainerImage(for: friend.uid))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(friend.name).font(AppFont.title(16)).foregroundStyle(Theme.textPrimary)
                                    Text(verbatim: "Lv \(friend.level) · \(friend.friendCode)")
                                        .font(AppFont.number(12, weight: .semibold))
                                        .foregroundStyle(Theme.textSecondary)
                                }
                                Spacer()
                                if sendingTo == friend.uid {
                                    ProgressView().tint(Theme.gold)
                                } else {
                                    Button("送出") { confirmFriend = friend }
                                        .buttonStyle(PillButtonStyle())
                                        .disabled(sendingTo != nil)
                                        // 掛在按鈕上，iPad／彈出框才會指向這個按鈕
                                        .confirmationDialog(
                                            "確定要送出嗎？",
                                            isPresented: Binding(
                                                get: { confirmFriend?.uid == friend.uid },
                                                set: { if !$0 { confirmFriend = nil } }
                                            ),
                                            titleVisibility: .visible
                                        ) {
                                            Button("送給 \(friend.name)") { send(to: friend) }
                                            Button("取消", role: .cancel) {}
                                        } message: {
                                            Text("送出後無法收回。")
                                        }
                                }
                            }
                            .padding(12)
                            .glassCard(cornerRadius: 18)
                        }
                    }
                }
            }
            if let errorText {
                Text(errorText).font(AppFont.ui(13)).foregroundStyle(Theme.danger)
            }
            Spacer(minLength: 0)
        }
        .padding(22)
        .onAppear {
            if let monster = app.monster(id: monsterID) { preview = MonsterPreview(monster) }
        }
    }

    private func notice(icon: String, text: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 22)).foregroundStyle(Theme.gold)
            Text(text).font(AppFont.ui(15)).foregroundStyle(Theme.textSecondary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(cornerRadius: 18)
    }

    private func send(to friend: Friend) {
        sendingTo = friend.uid
        errorText = nil
        Task {
            do {
                try await app.sendGift(monsterID: monsterID, to: friend)
                onSent()
            } catch {
                errorText = CloudService.message(for: error)
                sendingTo = nil
                Haptics.error()
            }
        }
    }
}
