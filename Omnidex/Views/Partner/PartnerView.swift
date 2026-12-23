import SwiftUI
import SwiftData
import Pow

/// 夥伴時光：摸摸、餵糖果、聽牠說話，培養好感度。
struct PartnerView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Monster.dexNumber) private var monsters: [Monster]

    @State private var pan: CGFloat = 0
    @State private var hop = 0
    @State private var reaction = LivingArt<AnyView>.Reaction.jump
    @State private var lean: Double = 0
    @State private var strokeDistance: CGFloat = 0
    @State private var lastTouch: CGPoint?
    @State private var hearts: [HeartParticle] = []
    @State private var line = ""
    @State private var lineID = 0
    @State private var candyFlight: UUID?
    @State private var munch = 0
    @State private var levelUp: LevelUpEvent?
    @State private var entered = false

    private struct HeartParticle: Identifiable {
        let id = UUID()
        var origin: CGPoint
        var drift: CGFloat
        var size: CGFloat
        var symbol: String
    }

    private var partner: Monster? {
        monsters.first { $0.monsterID == app.trainer.partnerID } ?? monsters.max { $0.power < $1.power }
    }

    var body: some View {
        ZStack {
            if let partner {
                PartnerHabitat(element: partner.element, seed: partner.monsterID, pan: pan)
                    .ignoresSafeArea()
                    .id(partner.monsterID)
                    .transition(.opacity)

                VStack(spacing: 0) {
                    header(partner)
                    stage(partner)
                    panel(partner)
                }
            } else {
                StarfieldBackground()
                VStack(spacing: 16) {
                    Text("還沒有夥伴").font(AppFont.title(20)).foregroundStyle(Theme.textPrimary)
                    Button("關閉") { dismiss() }.buttonStyle(GhostButtonStyle()).frame(width: 160)
                }
            }
        }
        .background(Theme.bgTop.ignoresSafeArea())
        .levelUpOverlay($levelUp)
        .onAppear {
            guard !entered else { return }
            withAnimation(.spring(duration: 0.7, bounce: 0.3).delay(0.15)) { entered = true }
            say(.greet)
        }
        .task(id: partner?.monsterID) { await idle() }
    }

    // MARK: 上方：名字與好感度

    private func header(_ partner: Monster) -> some View {
        let points = app.bondPoints(of: partner)
        let level = Bond.level(points: points)
        return HStack(alignment: .center, spacing: 12) {
            CircleIconButton(systemName: "xmark", size: 40) { dismiss() }
                .accessibilityLabel(Text("關閉"))
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 8) {
                    Text(partner.name)
                        .font(AppFont.title(18))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text(verbatim: "Lv \(partner.level)")
                        .font(AppFont.number(13, weight: .bold))
                        .foregroundStyle(Theme.textSecondary)
                        .contentTransition(.numericText())
                    Spacer(minLength: 0)
                    Text(Bond.title(level: level))
                        .font(AppFont.title(12))
                        .foregroundStyle(Theme.ink)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(LinearGradient(colors: [Color(hex: 0xFFC6E4), Color(hex: 0xFF8FC8)], startPoint: .top, endPoint: .bottom)))
                }
                BondHearts(points: points)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Theme.bgTop.opacity(0.62))
                    .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(.white.opacity(0.16), lineWidth: 1))
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 6)
    }

    // MARK: 中間：物靈

    private func stage(_ partner: Monster) -> some View {
        GeometryReader { proxy in
            let size = proxy.size
            // 糖果飛到嘴邊、愛心冒出來的位置都以物靈為準
            let artSide = min(size.width * 0.62, size.height * 0.62)
            let center = CGPoint(x: size.width / 2, y: size.height * 0.64)
            ZStack {
                // 腳下的光圈
                Ellipse()
                    .fill(RadialGradient(colors: [partner.element.color.opacity(0.75), partner.element.color.opacity(0.12), .clear], center: .center, startRadius: 4, endRadius: artSide * 0.6))
                    .frame(width: artSide * 1.25, height: artSide * 0.3)
                    .position(x: center.x, y: center.y + artSide * 0.47)
                Ellipse()
                    .fill(.black.opacity(0.35))
                    .frame(width: artSide * 0.6, height: artSide * 0.09)
                    .blur(radius: 6)
                    .position(x: center.x, y: center.y + artSide * 0.48)

                LivingArt(trigger: hop, reaction: reaction) {
                    AnyView(MonsterArtView(monster: partner))
                }
                .frame(width: artSide, height: artSide)
                .rotationEffect(.degrees(lean), anchor: .bottom)
                .changeEffect(.spray(origin: UnitPoint(x: 0.5, y: 0.45)) {
                    Circle().fill(Color(hex: 0xFF8FC8)).frame(width: 7, height: 7)
                }, value: munch)
                .contentShape(Rectangle())
                .gesture(strokeGesture(partner, center: center, side: artSide))
                .position(center)
                .scaleEffect(entered ? 1 : 0.6, anchor: .bottom)
                .opacity(entered ? 1 : 0)
                .id(partner.monsterID)
                .transition(.asymmetric(insertion: .scale(scale: 0.3, anchor: .bottom).combined(with: .opacity), removal: .opacity))
                .accessibilityElement()
                .accessibilityLabel(Text(partner.name))
                .accessibilityHint(Text("點兩下摸摸牠"))
                .accessibilityAction { petted(partner, at: center) }

                if !line.isEmpty {
                    SpeechBubble(text: line)
                        .id(lineID)
                        .frame(maxWidth: size.width * 0.8)
                        .position(x: size.width / 2, y: max(44, center.y - artSide * 0.5 - 50))
                        .transition(.scale(scale: 0.5, anchor: .bottom).combined(with: .opacity))
                        .allowsHitTesting(false)
                }

                ForEach(hearts) { heart in
                    FloatingHeart(symbol: heart.symbol, size: heart.size, drift: heart.drift)
                        .position(heart.origin)
                }
                .allowsHitTesting(false)

                if let candyFlight {
                    CandyFlight(from: CGPoint(x: size.width * 0.27, y: size.height + 36), to: CGPoint(x: center.x, y: center.y - artSide * 0.02))
                        .id(candyFlight)
                        .allowsHitTesting(false)
                }
            }
        }
    }

    /// 點一下或來回搓都算摸摸；拖曳時背景會跟著視差移動、物靈會往手指那邊歪
    private func strokeGesture(_ partner: Monster, center: CGPoint, side: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .local)
            .onChanged { value in
                let local = CGPoint(x: center.x - side / 2 + value.location.x, y: center.y - side / 2 + value.location.y)
                if let lastTouch {
                    strokeDistance += hypot(local.x - lastTouch.x, local.y - lastTouch.y)
                }
                lastTouch = local
                let offset = max(-1, min(1, (local.x - center.x) / (side / 2)))
                withAnimation(.interactiveSpring(duration: 0.25)) {
                    lean = offset * 7
                    pan = -offset * 0.8
                }
                // 每搓一小段就算一次
                if strokeDistance > 130 {
                    strokeDistance = 0
                    petted(partner, at: local, style: .squish)
                }
            }
            .onEnded { value in
                let moved = hypot(value.translation.width, value.translation.height)
                let local = CGPoint(x: center.x - side / 2 + value.location.x, y: center.y - side / 2 + value.location.y)
                lastTouch = nil
                strokeDistance = 0
                withAnimation(.spring(duration: 0.6, bounce: 0.45)) {
                    lean = 0
                    pan = 0
                }
                if moved < 12 { petted(partner, at: local) }
            }
    }

    // MARK: 下方：餵食、換夥伴

    private func panel(_ partner: Monster) -> some View {
        let isMax = partner.level >= Progression.maxLevel
        return VStack(spacing: 14) {
            HStack(spacing: 6) {
                Image(systemName: "hand.draw.fill").foregroundStyle(Color(hex: 0xFF8FC8))
                Text(app.petsLeftToday > 0 ? "點牠或來回摸摸，今天還能加 \(app.petsLeftToday) 次好感" : "今天的摸摸好感已經滿了，明天再來")
            }
            .font(AppFont.ui(13))
            .foregroundStyle(Theme.textSecondary)
            .contentTransition(.numericText())

            HStack(spacing: 12) {
                Button {
                    feed(partner)
                } label: {
                    HStack(spacing: 8) {
                        CandyIcon(size: 18)
                        Text(isMax ? "已滿級" : "餵糖果")
                        Text(verbatim: "×\(app.trainer.candies)")
                            .font(AppFont.number(15))
                            .contentTransition(.numericText())
                    }
                }
                .buttonStyle(GoldButtonStyle(height: 50))
                .disabled(isMax || candyFlight != nil)

                Button {
                    Haptics.impact(.medium)
                    react(.spin)
                    SoundFX.shared.play(.switchIn)
                    say(.idle)
                } label: {
                    Label("轉一圈", systemImage: "arrow.trianglehead.2.clockwise.rotate.90")
                }
                .buttonStyle(GhostButtonStyle(height: 50))
            }

            ScrollView(.horizontal) {
                HStack(spacing: 10) {
                    ForEach(monsters) { monster in
                        let isOn = monster.monsterID == partner.monsterID
                        Button {
                            guard !isOn else { return }
                            change(to: monster)
                        } label: {
                            MonsterArtView(monster: monster, size: .tile)
                                .padding(7)
                                .frame(width: 54, height: 54)
                                .background(Circle().fill(monster.element.deepColor.opacity(0.9)))
                                .overlay(Circle().strokeBorder(isOn ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(Color.white.opacity(0.15)), lineWidth: isOn ? 2.5 : 1))
                                .scaleEffect(isOn ? 1.06 : 0.94)
                        }
                        .buttonStyle(PressableStyle(scale: 0.88))
                        .accessibilityLabel(Text(monster.name))
                        .accessibilityAddTraits(isOn ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 4)
            }
            .scrollIndicators(.hidden)
            .padding(.horizontal, -18)
        }
        .padding(18)
        .background {
            UnevenRoundedRectangle(topLeadingRadius: 30, topTrailingRadius: 30, style: .continuous)
                .fill(Theme.bgTop.opacity(0.86))
                .overlay(alignment: .top) {
                    UnevenRoundedRectangle(topLeadingRadius: 30, topTrailingRadius: 30, style: .continuous)
                        .strokeBorder(LinearGradient(colors: [.white.opacity(0.22), .clear], startPoint: .top, endPoint: .center), lineWidth: 1)
                }
                .ignoresSafeArea(edges: .bottom)
        }
        .offset(y: entered ? 0 : 220)
    }

    // MARK: 動作

    private func react(_ kind: LivingArt<AnyView>.Reaction) {
        reaction = kind
        hop += 1
    }

    private func petted(_ partner: Monster, at point: CGPoint, style: LivingArt<AnyView>.Reaction? = nil) {
        let gain = app.pet(partner)
        react(style ?? [.jump, .wiggle, .squish].randomElement()!)
        Haptics.soft()
        SoundFX.shared.play(.tap)
        spawnHearts(at: point, count: gain.points > 0 ? 3 : 1)
        if hop % 3 == 1 || gain.points == 0 { say(gain.points > 0 ? .pet : .petFull) }
        if gain.newLevel != nil { spawnHearts(at: point, count: 9) }
    }

    private func feed(_ partner: Monster) {
        guard app.trainer.candies > 0 else {
            Haptics.warning()
            react(.wiggle)
            say(.noCandy)
            return
        }
        Haptics.tap()
        SoundFX.shared.play(.send)
        let flight = UUID()
        candyFlight = flight
        Task {
            try? await Task.sleep(for: .seconds(CandyFlight.duration))
            guard candyFlight == flight else { return }
            candyFlight = nil
            let level = partner.level, power = partner.power
            guard app.useCandy(on: partner) != nil else { return }
            munch += 1
            react(.squish)
            Haptics.impact(.medium)
            if partner.level > level {
                try? await Task.sleep(for: .seconds(0.35))
                levelUp = LevelUpEvent(monster: partner, fromLevel: level, toLevel: partner.level, fromPower: power, toPower: partner.power)
            } else {
                say(.feed)
            }
        }
    }

    private func change(to monster: Monster) {
        Haptics.selection()
        SoundFX.shared.play(.switchIn)
        withAnimation(.spring(duration: 0.55, bounce: 0.3)) {
            app.updateTrainer { $0.partnerID = monster.monsterID }
            hearts = []
        }
        app.updateWidget()
        say(.greet)
    }

    private func say(_ moment: PartnerLines.Moment) {
        guard let partner else { return }
        let text = PartnerLines.pick(moment, name: partner.name, material: partner.material, bond: app.bondLevel(of: partner), avoiding: line)
        lineID += 1
        withAnimation(.spring(duration: 0.4, bounce: 0.4)) { line = text }
    }

    private func spawnHearts(at point: CGPoint, count: Int) {
        guard !Motion.isReduced else { return }
        let new = (0..<count).map { _ in
            HeartParticle(
                origin: CGPoint(x: point.x + .random(in: -26...26), y: point.y + .random(in: -18...10)),
                drift: .random(in: -46...46), size: .random(in: 15...28),
                symbol: Bool.random() ? "heart.fill" : "sparkle"
            )
        }
        hearts.append(contentsOf: new)
        let ids = Set(new.map(\.id))
        Task {
            try? await Task.sleep(for: .seconds(1.4))
            hearts.removeAll { ids.contains($0.id) }
        }
    }

    /// 放著不管時，過一陣子會自己動一下、說句話
    private func idle() async {
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(.random(in: 6...9)))
            guard !Task.isCancelled, lastTouch == nil, candyFlight == nil, levelUp == nil else { continue }
            if !Motion.isReduced { react([.jump, .wiggle].randomElement()!) }
            say(.idle)
        }
    }
}

// MARK: - 元件

/// 五顆心：目前這一級會填到一半
struct BondHearts: View {
    var points: Int
    var size: CGFloat = 15

    var body: some View {
        let level = Bond.level(points: points)
        let progress = Bond.progress(points: points)
        HStack(spacing: size * 0.3) {
            ForEach(1...Bond.maxLevel, id: \.self) { index in
                let fill = index < level || level == Bond.maxLevel ? 1 : index == level ? progress : 0
                ZStack {
                    Image(systemName: "heart.fill").foregroundStyle(Color.white.opacity(0.26))
                    GrowingProgress(value: fill, delay: 0.1 + Double(index) * 0.06) { shown in
                        Image(systemName: "heart.fill")
                            .foregroundStyle(LinearGradient(colors: [Color(hex: 0xFFB3DA), Color(hex: 0xFF6FA8)], startPoint: .top, endPoint: .bottom))
                            .mask(alignment: .bottom) {
                                GeometryReader { proxy in
                                    Rectangle()
                                        .frame(height: proxy.size.height * max(0, min(1, shown)))
                                        .frame(maxHeight: .infinity, alignment: .bottom)
                                }
                            }
                    }
                }
                .font(.system(size: size, weight: .bold))
            }
        }
        .accessibilityElement()
        .accessibilityLabel(Text("好感度 \(level) 級"))
    }
}

/// 物靈的對話泡泡（尾巴朝下）
struct SpeechBubble: View {
    var text: String

    var body: some View {
        TypewriterText(text: text, font: AppFont.story(17), speed: 0.03)
            .foregroundStyle(Theme.ink)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 18)
            .padding(.top, 11)
            .padding(.bottom, 21)
            .background {
                BubbleShape()
                    .fill(Color(hex: 0xFFFBF0).opacity(0.96))
                    .shadow(color: .black.opacity(0.28), radius: 10, y: 5)
            }
            .accessibilityElement()
            .accessibilityLabel(Text(text))
    }
}

private struct BubbleShape: Shape {
    func path(in rect: CGRect) -> Path {
        let tail: CGFloat = 10
        let body = CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height - tail)
        var path = Path(roundedRect: body, cornerRadius: min(20, body.height / 2), style: .continuous)
        path.move(to: CGPoint(x: rect.midX - 10, y: body.maxY - 1))
        path.addQuadCurve(to: CGPoint(x: rect.midX + 2, y: rect.maxY), control: CGPoint(x: rect.midX - 3, y: body.maxY + 3))
        path.addQuadCurve(to: CGPoint(x: rect.midX + 11, y: body.maxY - 1), control: CGPoint(x: rect.midX + 3, y: body.maxY + 4))
        path.closeSubpath()
        return path
    }
}

/// 往上飄、左右晃、慢慢消失的愛心
private struct FloatingHeart: View {
    var symbol: String
    var size: CGFloat
    var drift: CGFloat
    @State private var up = false

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size, weight: .bold))
            .foregroundStyle(symbol == "sparkle" ? AnyShapeStyle(Theme.goldLight) : AnyShapeStyle(LinearGradient(colors: [Color(hex: 0xFFC6E4), Color(hex: 0xFF6FA8)], startPoint: .top, endPoint: .bottom)))
            .shadow(color: Color(hex: 0xFF6FA8).opacity(0.6), radius: 6)
            .scaleEffect(up ? 1 : 0.2)
            .rotationEffect(.degrees(up ? Double(drift) * 0.4 : 0))
            .offset(x: up ? drift : 0, y: up ? -130 : 0)
            .opacity(up ? 0 : 1)
            .onAppear { withAnimation(.easeOut(duration: 1.25)) { up = true } }
    }
}

/// 糖果從按鈕拋進物靈嘴裡
private struct CandyFlight: View {
    static let duration = 0.62
    var from: CGPoint
    var to: CGPoint
    @State private var progress: CGFloat = 0

    var body: some View {
        CandyIcon(size: 30)
            .modifier(ArcPosition(progress: progress, from: from, to: to))
            .onAppear {
                withAnimation(.timingCurve(0.35, 0.1, 0.6, 1, duration: Self.duration)) { progress = 1 }
            }
    }
}

private struct ArcPosition: ViewModifier, Animatable {
    var progress: CGFloat
    var from: CGPoint
    var to: CGPoint

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        let peak = CGPoint(x: (from.x + to.x) / 2 - 30, y: min(from.y, to.y) - 90)
        let u = 1 - progress
        let x = u * u * from.x + 2 * u * progress * peak.x + progress * progress * to.x
        let y = u * u * from.y + 2 * u * progress * peak.y + progress * progress * to.y
        content
            .rotationEffect(.degrees(Double(progress) * 540))
            .scaleEffect(progress > 0.85 ? 1 - (progress - 0.85) * 4 : 1)
            .position(x: x, y: y)
    }
}

// MARK: - 圖鑑最上方的夥伴卡

struct PartnerHeroCard: View {
    @Environment(AppModel.self) private var app
    let partner: Monster
    @State private var hop = 0

    var body: some View {
        let points = app.bondPoints(of: partner)
        ZStack(alignment: .leading) {
            PartnerHabitat(element: partner.element, seed: partner.monsterID, showsParticles: true, horizon: 0.62)
            LinearGradient(colors: [Theme.bgTop.opacity(0.78), Theme.bgTop.opacity(0.35), .clear], startPoint: .leading, endPoint: UnitPoint(x: 0.68, y: 0.5))

            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("今日夥伴")
                        .font(AppFont.title(12))
                        .foregroundStyle(Theme.goldLight)
                    Text(partner.name)
                        .font(AppFont.display(24))
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.5), radius: 4, y: 2)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    BondHearts(points: points, size: 13)
                    HStack(spacing: 5) {
                        Text(app.petsLeftToday > 0 ? "陪牠玩一下" : "去看看牠")
                        Image(systemName: "chevron.right").font(.system(size: 10, weight: .heavy))
                    }
                    .font(AppFont.title(13))
                    .foregroundStyle(Theme.ink)
                    .padding(.horizontal, 12)
                    .frame(height: 30)
                    .background(Capsule().fill(Theme.goldGradient))
                    .padding(.top, 2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                LivingArt(trigger: hop) {
                    MonsterArtView(monster: partner)
                }
                .frame(width: 138, height: 138)
                .background(alignment: .bottom) {
                    Ellipse()
                        .fill(RadialGradient(colors: [partner.element.color.opacity(0.7), .clear], center: .center, startRadius: 2, endRadius: 74))
                        .frame(width: 148, height: 30)
                        .offset(y: 8)
                }
                .padding(.trailing, 6)
            }
            .padding(.horizontal, 16)
        }
        .frame(height: 168)
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        // 裁切只管畫面；場景比卡片大，沒有這行連標題那一帶都點得到
        .contentShape([.interaction, .accessibility], RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(LinearGradient(colors: [.white.opacity(0.4), partner.element.color.opacity(0.5), .white.opacity(0.1)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.2)
        }
        .cardShadow(cornerRadius: 26, color: partner.element.color.opacity(0.3), radius: 16, y: 8)
        .task(id: partner.monsterID) {
            // 偶爾自己跳一下，提醒玩家牠是活的
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(.random(in: 4...7)))
                guard !Task.isCancelled, !Motion.isReduced, app.selectedTab == .dex else { continue }
                hop += 1
            }
        }
    }
}
