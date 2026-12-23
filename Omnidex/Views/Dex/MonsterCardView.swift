import SwiftUI
import TipKit
import Glur
import Pow

/// 可翻面的物靈卡：正面是插圖與資料，背面是原照片與捕獲情境。可以用手指傾斜卡片看箔光。
struct MonsterCardView: View {
    let monster: Monster
    var showsFlipTip = true
    @State private var angle: Double = 0
    @State private var tilt: CGSize = .zero
    @State private var borderRotation: Double = 0
    @State private var poke = 0
    private let flipTip = FlipCardTip()

    private var isFlipped: Bool { angle >= 90 }

    var body: some View {
        FlipContainer(angle: angle) {
            front
        } back: {
            back
        }
        .rotation3DEffect(.degrees(Double(tilt.height) * -8), axis: (x: 1, y: 0, z: 0), perspective: 0.6)
        .rotation3DEffect(.degrees(Double(tilt.width) * 8), axis: (x: 0, y: 1, z: 0), perspective: 0.6)
        // 按住 0.2 秒再拖曳才會傾斜卡片；直接滑動交給捲動（UIKit 長按手勢會自動讓位給捲動）
        .gesture(TiltPressGesture { translation in
            if let translation {
                if tilt == .zero { Haptics.soft() }
                tilt = CGSize(
                    width: max(-1, min(1, translation.width / 160)),
                    height: max(-1, min(1, translation.height / 220))
                )
            } else {
                withAnimation(.spring(duration: 0.6, bounce: 0.45)) { tilt = .zero }
            }
        })
        .onAppear {
            guard monster.rarity == .legendary, !EffectsMode.shared.isReduced else { return }
            withAnimation(.linear(duration: 6).repeatForever(autoreverses: false)) { borderRotation = 360 }
        }
    }

    private func flip() {
        Haptics.soft()
        SoundFX.shared.play(.flip)
        flipTip.invalidate(reason: .actionPerformed)
        withAnimation(.spring(duration: 0.7, bounce: 0.25)) {
            angle = isFlipped ? 0 : 180
        }
    }

    // MARK: 共用

    private var header: some View {
        HStack(spacing: 8) {
            RarityBadge(rarity: monster.rarity, isShiny: monster.isShiny, size: 13)
            Text(verbatim: monster.dexNumberText)
                .font(.system(size: 14, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(Theme.textSecondary)
            if monster.evolutionStage > 0 { EvolutionStars(stage: monster.evolutionStage) }
            Spacer()
            Button(action: flip) {
                Label(isFlipped ? "看插圖" : "翻面看原照片", systemImage: "arrow.triangle.2.circlepath")
                    .font(AppFont.title(13))
                    .foregroundStyle(Theme.textPrimary)
                    .padding(.horizontal, 12)
                    .frame(height: 32)
                    .background(Capsule().fill(Color.white.opacity(0.06)))
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.2), lineWidth: 1))
            }
            .buttonStyle(PressableStyle(scale: 0.92))
            .popoverTip(showsFlipTip ? flipTip : nil)
            .tipImageStyle(Theme.gold)
        }
        .padding(.horizontal, 14)
        .padding(.top, 14)
        .padding(.bottom, 10)
    }

    private var frameBorder: some View {
        RoundedRectangle(cornerRadius: 26, style: .continuous)
            .strokeBorder(
                monster.rarity == .legendary
                    ? AnyShapeStyle(AngularGradient(colors: monster.rarity.gradientColors + [monster.rarity.gradientColors[0]], center: .center, angle: .degrees(borderRotation)))
                    : AnyShapeStyle(LinearGradient(colors: monster.rarity.gradientColors, startPoint: .topLeading, endPoint: .bottomTrailing)),
                lineWidth: monster.rarity >= .epic ? 3 : 2.2
            )
    }

    private func cardChrome<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .background(
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .fill(LinearGradient(colors: [Color(hex: 0x1B2356), Color(hex: 0x111840)], startPoint: .top, endPoint: .bottom))
            )
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
            .holoFoil(tilt: tilt, strength: monster.isShiny ? 0.9 : 0.5, isActive: monster.rarity >= .epic || monster.isShiny, keepsCenterClear: true)
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
            .overlay(frameBorder)
            .cardShadow(cornerRadius: 26, color: monster.rarity.color.opacity(monster.rarity >= .rare ? 0.35 : 0.1), radius: 22, y: 10)
    }

    // MARK: 正面

    private var front: some View {
        cardChrome {
            VStack(alignment: .leading, spacing: 0) {
                header
                ZStack {
                    ElementStage(element: monster.element, showsParticles: true)
                    LivingArt(trigger: poke) {
                        MonsterArtView(monster: monster)
                    }
                    .padding(.horizontal, 40)
                    .padding(.vertical, 18)
                    .offset(x: tilt.width * -14, y: tilt.height * -10)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        poke += 1
                        Haptics.soft()
                        SoundFX.shared.play(.tap)
                    }
                }
                .frame(height: 236)
                .clipped()
                .overlay(alignment: .bottom) {
                    LinearGradient(colors: [.clear, Color(hex: 0x161E4C)], startPoint: .top, endPoint: .bottom)
                        .frame(height: 36)
                }

                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .center, spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(monster.name)
                                .font(AppFont.display(30))
                                .foregroundStyle(Theme.textPrimary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                            Text(verbatim: "\(monster.species) · Lv \(monster.level)")
                                .font(AppFont.ui(13))
                                .foregroundStyle(Theme.textSecondary)
                        }
                        Spacer(minLength: 4)
                        MaterialChip(material: monster.material)
                        ElementChip(element: monster.element)
                    }

                    Text(monster.dexDescription)
                        .font(AppFont.story(16))
                        .lineSpacing(5)
                        .foregroundStyle(Theme.textPrimary.opacity(0.88))
                        .fixedSize(horizontal: false, vertical: true)

                    StatBars(stats: monster.stats, tint: monster.element.color)

                    VStack(alignment: .leading, spacing: 8) {
                        Text("技能").font(AppFont.title(13)).foregroundStyle(Theme.textSecondary)
                        SkillChips(skills: monster.skills, material: monster.material)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 18)
                .padding(.top, 4)
            }
        }
    }

    // MARK: 背面

    private var back: some View {
        cardChrome {
            VStack(alignment: .leading, spacing: 0) {
                header
                ZStack {
                    // 花紋圖是 5:7 直圖、填滿後比這一格高；不讓它接收點擊，
                    // 否則超出的上半部會蓋住頂端的「看插圖」按鈕（.clipped() 只裁畫面、不裁點擊範圍）
                    CardBackPattern()
                        .allowsHitTesting(false)
                    if let image = ImageStore.image(data: monster.photo, id: monster.monsterID, kind: "photo") {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 230, height: 270)
                            .clipped()
                            // Glur：只在最底邊漸進模糊，讓照片柔柔地接到白邊；範圍再大就會糊到拍的東西
                            .glur(radius: 4, offset: 0.9, interpolation: 0.1, direction: .down, noise: 0.06)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                            .padding(10)
                            .padding(.bottom, 26)
                            .background(Color(hex: 0xF7F2E6), in: RoundedRectangle(cornerRadius: 8))
                            .overlay(alignment: .bottom) {
                                Text(monster.displaySourceName)
                                    .font(AppFont.story(15))
                                    .foregroundStyle(Color(hex: 0x3A3550))
                                    .padding(.bottom, 6)
                            }
                            // 先合成一張再轉，斜邊才不會有鋸齒
                            .padding(1)
                            .drawingGroup()
                            .rotationEffect(.degrees(-3))
                            .shadow(color: .black.opacity(0.5), radius: 12, y: 8)
                    }
                }
                .frame(height: 340)
                .frame(maxWidth: .infinity)
                .clipped()
                .contentShape(Rectangle())
                .overlay(alignment: .bottom) {
                    if monster.photo == nil {
                        // 沒有原照片（示範物靈、好友送的卡）：只留卡背紋樣，底部一個說明膠囊
                        Label(monster.receivedFrom.map { String(localized: "來自 \($0) 的禮物") } ?? String(localized: "沒有原照片"),
                              systemImage: monster.receivedFrom == nil ? "photo.badge.exclamationmark" : "gift.fill")
                            .font(AppFont.title(13))
                            .foregroundStyle(Theme.goldLight)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .background(Capsule().fill(Color.black.opacity(0.55)))
                            .overlay(Capsule().strokeBorder(Theme.gold.opacity(0.4), lineWidth: 1))
                            .padding(.bottom, 14)
                    }
                }

                VStack(alignment: .leading, spacing: 12) {
                    infoRow("clock.fill", Text(monster.capturedAt, format: .dateTime.year().month().day().hour().minute()))
                    if let place = monster.placeName {
                        infoRow("mappin.and.ellipse", Text(place))
                    } else if let lat = monster.latitude, let lon = monster.longitude {
                        infoRow("mappin.and.ellipse", Text(verbatim: String(format: "%.4f, %.4f", lat, lon)))
                    }
                    if let weather = monster.weather {
                        infoRow(weather.symbol, Text(weather.displayName))
                    }
                    infoRow("eye.fill", Text("辨識為「\(monster.displaySourceName)」"))
                    infoRow("dice.fill", Text("稀有度分數 \(monster.rarityScore)"))
                    if let from = monster.receivedFrom {
                        infoRow("gift.fill", Text("\(from) 送的禮物"))
                    }
                }
                .padding(18)
            }
        }
    }

    private func infoRow(_ icon: String, _ text: Text) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.gold)
                .frame(width: 22)
            text
                .font(AppFont.ui(15))
                .foregroundStyle(Theme.textPrimary.opacity(0.9))
        }
    }
}

/// 翻面容器：轉到 90 度時切換正反面
struct FlipContainer<Front: View, Back: View>: View, Animatable {
    var angle: Double
    @ViewBuilder var front: () -> Front
    @ViewBuilder var back: () -> Back

    var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    var body: some View {
        // 兩面各自轉：正面轉 angle、背面轉 angle - 180。靜止時兩面都沒有 3D 變換，
        // 看不到的那一面也不接收點擊。
        ZStack {
            front()
                .opacity(angle < 90 ? 1 : 0)
                .allowsHitTesting(angle < 90)
                .rotation3DEffect(.degrees(angle), axis: (x: 0, y: 1, z: 0), perspective: 0.45)
            back()
                .opacity(angle >= 90 ? 1 : 0)
                .allowsHitTesting(angle >= 90)
                .rotation3DEffect(.degrees(angle - 180), axis: (x: 0, y: 1, z: 0), perspective: 0.45)
        }
    }
}

/// 卡背花紋：有 Gemini 圖就用圖，沒有就用程式畫的星圖紋章
struct CardBackPattern: View {
    var body: some View {
        if let image = UIImage(named: "card_back") {
            // 填滿後會超出框；純裝飾，不接收點擊（不然會蓋住旁邊的按鈕）
            Image(uiImage: image).resizable().scaledToFill()
                .allowsHitTesting(false)
        } else {
            ZStack {
                LinearGradient(colors: [Color(hex: 0x141B48), Color(hex: 0x0C1132)], startPoint: .top, endPoint: .bottom)
                ForEach(0..<3, id: \.self) { ring in
                    Circle()
                        .strokeBorder(Theme.gold.opacity(0.22 - Double(ring) * 0.05), style: StrokeStyle(lineWidth: 1, dash: ring == 1 ? [4, 6] : []))
                        .frame(width: 130 + CGFloat(ring) * 70)
                }
                Image(systemName: "eye")
                    .font(.system(size: 60, weight: .ultraLight))
                    .foregroundStyle(Theme.gold.opacity(0.3))
                Image(systemName: "sparkle")
                    .font(.system(size: 16))
                    .foregroundStyle(Theme.gold.opacity(0.5))
            }
        }
    }
}

// MARK: - 能力值、技能

struct StatBars: View {
    let stats: MonsterStats
    var tint: Color
    var maxValue: Double = 150
    @State private var appeared = false

    var body: some View {
        VStack(spacing: 9) {
            row("HP", stats.hp, 0)
            row("攻擊", stats.attack, 1)
            row("防禦", stats.defense, 2)
            row("速度", stats.speed, 3)
        }
        .onAppear {
            withAnimation(.spring(duration: 0.9, bounce: 0.2).delay(0.15)) { appeared = true }
        }
    }

    private func row(_ title: LocalizedStringKey, _ value: Int, _ index: Int) -> some View {
        HStack(spacing: 12) {
            Text(title)
                .font(AppFont.ui(14))
                .foregroundStyle(Theme.textSecondary)
                .frame(width: 38, alignment: .leading)
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.07))
                    Capsule()
                        .fill(LinearGradient(colors: [tint.opacity(0.75), tint], startPoint: .leading, endPoint: .trailing))
                        .frame(width: appeared ? proxy.size.width * min(1, Double(value) / maxValue) : 0)
                        .shadow(color: tint.opacity(0.6), radius: 5)
                        .animation(.spring(duration: 0.9, bounce: 0.2).delay(Double(index) * 0.06), value: appeared)
                }
            }
            .frame(height: 8)
            CountUp(value: value, delay: 0.15 + Double(index) * 0.06)
                .font(AppFont.number(15, weight: .bold))
                .foregroundStyle(Theme.textPrimary)
                .frame(width: 34, alignment: .trailing)
        }
    }
}

struct SkillChips: View {
    let skills: [Skill]
    let material: Material

    var body: some View {
        FlowLayout(spacing: 8) {
            ForEach(Array(skills.enumerated()), id: \.offset) { _, skill in
                let kind = BattleRules.kind(of: skill, material: material)
                HStack(spacing: 6) {
                    if let element = skill.element {
                        Image(systemName: element.symbol).font(.system(size: 11, weight: .bold)).foregroundStyle(element.color)
                    } else if skill.isHealing {
                        Image(systemName: "cross.case.fill").font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.success)
                    } else {
                        Image(systemName: material.symbol).font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.textSecondary)
                    }
                    Text(skill.name).font(AppFont.title(14)).foregroundStyle(Theme.textPrimary)
                    Group {
                        if skill.isHealing {
                            Text("回復")
                        } else if let element = skill.element {
                            Text(verbatim: "\(element.name) \(skill.power)")
                        } else {
                            Text(verbatim: "\(material.name) \(skill.power)")
                        }
                    }
                    .font(AppFont.ui(12))
                    .foregroundStyle(Theme.textSecondary)
                    // 對戰中的特色（灼傷、連擊、吸取…），組隊前就看得到
                    if !skill.isHealing {
                        Text(kind.tag)
                            .font(AppFont.title(11))
                            .foregroundStyle(skill.element?.color ?? Theme.goldLight)
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityHint(Text(kind.detail))
                .padding(.horizontal, 12)
                .frame(height: 34)
                .background(Capsule().fill(Color.white.opacity(0.05)))
                .overlay(Capsule().strokeBorder((skill.element?.color ?? Theme.border).opacity(0.5), lineWidth: 1))
            }
        }
    }
}

/// 自動換行的排列
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, maxX: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > width, x > 0 {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            x += size.width + spacing
            maxX = max(maxX, x - spacing)
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: min(width, maxX), height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX, x > bounds.minX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

// MARK: - 按住傾斜手勢

/// 長按後拖曳回報位移，放開回報 nil。用 UIKit 長按，捲動優先、不會卡住 ScrollView。
struct TiltPressGesture: UIGestureRecognizerRepresentable {
    var onChange: (CGSize?) -> Void

    final class Recognizer: UILongPressGestureRecognizer {
        var origin: CGPoint = .zero
    }

    func makeUIGestureRecognizer(context: Context) -> Recognizer {
        let recognizer = Recognizer()
        recognizer.minimumPressDuration = 0.2
        recognizer.allowableMovement = 10
        return recognizer
    }

    func handleUIGestureRecognizerAction(_ recognizer: Recognizer, context: Context) {
        let point = recognizer.location(in: recognizer.view)
        switch recognizer.state {
        case .began:
            recognizer.origin = point
            onChange(.zero)
        case .changed:
            onChange(CGSize(width: point.x - recognizer.origin.x, height: point.y - recognizer.origin.y))
        default:
            onChange(nil)
        }
    }
}
