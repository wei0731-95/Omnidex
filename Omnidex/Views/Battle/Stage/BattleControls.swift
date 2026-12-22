import SwiftUI

// MARK: - 招式說明（對戰面板、圖鑑共用）

extension MoveKind {
    /// 按鈕上的短標籤
    var tag: String {
        switch self {
        case .elemental(let element):
            switch element {
            case .fire: String(localized: "灼傷 30%")
            case .water: String(localized: "濕透 30%")
            case .thunder: String(localized: "麻痺 30%")
            case .dark: String(localized: "恐懼 30%")
            case .wind: String(localized: "先制")
            case .light: String(localized: "聖光回復")
            }
        case .technique(let material):
            switch material {
            case .metal: String(localized: "鐵壁・先制")
            case .fabric: String(localized: "纏繞")
            case .paperWood: String(localized: "連擊 2–4")
            case .plastic: String(localized: "回彈")
            case .glassCeramic: String(localized: "會心 60%")
            case .food: String(localized: "吸取")
            case .plant: String(localized: "寄生")
            case .electronic: String(localized: "超頻")
            }
        case .recover: String(localized: "回復・淨化")
        case .ultimate: String(localized: "必殺")
        }
    }

    /// 長按看到的完整說明。數字直接取自規則，改平衡時說明不會對不上。
    var detail: String {
        func percent(_ value: Double) -> Int { Int((value * 100).rounded()) }
        switch self {
        case .elemental(let element):
            switch element {
            case .fire:
                return String(localized: "\(percent(BattleRules.statusChance))% 機率讓對手灼傷，3 回合內每回合扣 \(percent(BattleRules.burnRatio))% 體力。")
            case .water:
                return String(localized: "\(percent(BattleRules.statusChance))% 機率讓對手濕透，速度下降 \(percent(1 - BattleRules.soakedSpeed))%。")
            case .thunder:
                return String(localized: "\(percent(BattleRules.statusChance))% 機率讓對手麻痺，可能整回合動不了。")
            case .dark:
                return String(localized: "\(percent(BattleRules.statusChance))% 機率讓對手恐懼，攻擊下降 \(percent(1 - BattleRules.fearAttack))%。")
            case .wind:
                return String(localized: "威力稍低，但一定搶先出手。")
            case .light:
                return String(localized: "回復造成傷害的 \(percent(BattleRules.holyHealRatio))%。")
            }
        case .technique(let material):
            switch material {
            case .metal:
                return String(localized: "搶先架起鐵壁：這回合受到的傷害減少 \(percent(BattleRules.guardReduction))%，並反彈一部分。連續使用容易失敗。")
            case .fabric:
                return String(localized: "纏住對手，速度減半、防禦下降。比對手快時很容易打出會心。")
            case .paperWood:
                return String(localized: "連續攻擊 2 到 4 下，每一下都可能會心。")
            case .plastic:
                return String(localized: "上次出手後受到的傷害越多，威力越高，最多兩倍。")
            case .glassCeramic:
                return String(localized: "\(percent(BattleRules.glassCrit))% 機率會心，但自己會受到一點反作用力。")
            case .food:
                return String(localized: "回復造成傷害的 \(percent(BattleRules.drainRatio))%。")
            case .plant:
                return String(localized: "種下寄生種子，3 回合內每回合吸走對手 \(percent(BattleRules.leechRatio))% 體力。")
            case .electronic:
                return String(localized: "這回合蓄能不攻擊，下一招威力變成 \(percent(BattleRules.chargeMultiplier))%。必殺技前先超頻最划算。")
            }
        case .recover:
            return String(localized: "回復 \(percent(BattleEngine.healRatio))% 體力，並解除所有異常狀態。")
        case .ultimate(let element):
            let base = String(localized: "能量集滿才能用。威力極高，而且無視對手一部分防禦。")
            if let status = BattleRules.inflicts(element) {
                return base + String(localized: "一定會讓對手\(status.name)。")
            }
            return base
        }
    }

    func symbol(material: Material) -> String {
        switch self {
        case .elemental(let element): element.symbol
        case .technique: material.symbol
        case .recover: "cross.case.fill"
        case .ultimate: "sparkles"
        }
    }

    func tint(owner: Element) -> Color {
        switch self {
        case .elemental(let element): element.color
        case .technique: owner.color.mix(with: .white, by: 0.45)
        case .recover: Theme.success
        case .ultimate: Theme.gold
        }
    }
}

// MARK: - 指令面板

/// 四個行動（三招加必殺）排成 2×2，下面一排是可以換上場的隊友
struct BattleCommandPanel: View {
    let team: [Combatant]
    let activeIndex: Int
    let foe: Combatant
    let actions: [BattleAction]
    var isEnabled: Bool
    var choose: (BattleAction) -> Void

    var body: some View {
        let me = team[activeIndex]
        VStack(spacing: 8) {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(me.skills.indices.prefix(3), id: \.self) { index in
                    MoveCard(action: .skill(index), me: me, foe: foe, isEnabled: isEnabled && actions.contains(.skill(index)), choose: choose)
                }
                UltimateCard(me: me, foe: foe, isEnabled: isEnabled, choose: choose)
            }
            if team.count > 1 { bench }
        }
        .animation(.easeOut(duration: 0.2), value: isEnabled)
    }

    private var bench: some View {
        HStack(spacing: 8) {
            Text("換人")
                .font(AppFont.title(12))
                .foregroundStyle(Theme.textSecondary)
            ForEach(team.indices.filter { $0 != activeIndex }, id: \.self) { index in
                BenchButton(fighter: team[index], foe: foe, isEnabled: isEnabled && actions.contains(.switchTo(index))) {
                    choose(.switchTo(index))
                }
            }
        }
        .frame(height: 46)
    }
}

private struct MoveCard: View {
    let action: BattleAction
    let me: Combatant
    let foe: Combatant
    var isEnabled: Bool
    var choose: (BattleAction) -> Void

    var body: some View {
        if let move = BattleRules.move(action, for: me) {
            let tint = move.kind.tint(owner: me.element)
            MoveButton(move: move, tint: tint, isEnabled: isEnabled) {
                choose(action)
            } label: {
                HStack(spacing: 9) {
                    Image(systemName: move.kind.symbol(material: me.material))
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(tint)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(tint.opacity(0.18)))
                        .overlay(Circle().strokeBorder(tint.opacity(0.5), lineWidth: 1))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(move.name)
                            .font(AppFont.title(15))
                            .foregroundStyle(Theme.textPrimary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.65)
                        HStack(spacing: 5) {
                            Text(move.kind.tag)
                                .font(AppFont.title(10))
                                .foregroundStyle(tint)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1.5)
                                .background(Capsule().fill(tint.opacity(0.15)))
                            Spacer(minLength: 0)
                            trailing(move)
                        }
                    }
                }
                .padding(.horizontal, 9)
                .frame(maxWidth: .infinity, minHeight: 62)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.surface.opacity(0.94)))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(tint.opacity(0.45), lineWidth: 1))
            }
            .opacity(isEnabled ? 1 : 0.5)
        }
    }

    @ViewBuilder
    private func trailing(_ move: MoveInfo) -> some View {
        if move.kind == .recover {
            Text("剩 \(me.healsLeft) 次")
                .font(AppFont.ui(11))
                .foregroundStyle(Theme.textSecondary)
        } else if move.kind.isAttack {
            let element: Element? = if case .elemental(let e) = move.kind { e } else { nil }
            DamageEstimate(action: action, me: me, foe: foe, total: BattleEngine.matchup(element: element, defender: foe).total)
        }
    }
}

/// 預估傷害＋相剋箭頭
private struct DamageEstimate: View {
    let action: BattleAction
    let me: Combatant
    let foe: Combatant
    let total: Double
    /// 指定顏色（必殺卡是金底，灰字看不清楚）
    var tint: Color?

    var body: some View {
        if let range = BattleEngine.damageRange(action, attacker: me, defender: foe) {
            let color = tint ?? (total > 1 ? Theme.success : total < 1 ? Theme.danger : Theme.textSecondary)
            HStack(spacing: 2) {
                if total != 1 {
                    Image(systemName: total > 1 ? "arrowtriangle.up.fill" : "arrowtriangle.down.fill")
                        .font(.system(size: 8, weight: .black))
                }
                Text(verbatim: "\(range.lowerBound)–\(range.upperBound)")
                    .font(AppFont.number(11, weight: .bold))
            }
            .foregroundStyle(color)
            .fixedSize()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(total > 1
                ? Text("效果絕佳，預估傷害 \(range.lowerBound) 到 \(range.upperBound)")
                : Text("預估傷害 \(range.lowerBound) 到 \(range.upperBound)"))
        }
    }
}

private struct UltimateCard: View {
    let me: Combatant
    let foe: Combatant
    var isEnabled: Bool
    var choose: (BattleAction) -> Void

    var body: some View {
        let ready = me.isUltimateReady
        let color = me.element.color
        if let move = BattleRules.move(.ultimate, for: me) {
            MoveButton(move: move, tint: Theme.gold, isEnabled: isEnabled && ready) {
                choose(.ultimate)
            } label: {
                HStack(spacing: 9) {
                    ZStack {
                        Circle().stroke(Color.black.opacity(0.35), lineWidth: 4)
                        Circle()
                            .trim(from: 0, to: min(1, Double(me.energy) / Double(BattleRules.maxEnergy)))
                            .stroke(ready ? AnyShapeStyle(.white) : AnyShapeStyle(Color(hex: 0xB794FF)), style: StrokeStyle(lineWidth: 4, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        Image(systemName: "sparkles")
                            .font(.system(size: 14, weight: .black))
                            .foregroundStyle(ready ? .white : Theme.textTertiary)
                    }
                    .frame(width: 32, height: 32)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(move.name)
                            .font(AppFont.title(15))
                            .foregroundStyle(ready ? .white : Theme.textSecondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                        HStack(spacing: 5) {
                            if ready {
                                Text("必殺")
                                    .font(AppFont.title(10))
                                    .foregroundStyle(Theme.ink)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1.5)
                                    .background(Capsule().fill(Theme.goldLight))
                                Spacer(minLength: 0)
                                DamageEstimate(
                                    action: .ultimate, me: me, foe: foe,
                                    total: BattleEngine.matchup(element: me.element, defender: foe).total, tint: .white
                                )
                            } else {
                                Text("能量 \(me.energy)%")
                                    .font(AppFont.ui(11))
                                    .foregroundStyle(Theme.textTertiary)
                            }
                        }
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 9)
                .frame(maxWidth: .infinity, minHeight: 62)
                .background {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(ready
                              ? AnyShapeStyle(LinearGradient(colors: [color.mix(with: .black, by: 0.25), color.mix(with: Theme.goldDeep, by: 0.5)], startPoint: .topLeading, endPoint: .bottomTrailing))
                              : AnyShapeStyle(Theme.surface.opacity(0.7)))
                }
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(ready ? Theme.goldLight : Theme.border.opacity(0.6), lineWidth: ready ? 1.8 : 1))
            }
            .modifier(ReadyGlow(active: ready && isEnabled))
        }
    }
}

private struct ReadyGlow: ViewModifier {
    var active: Bool
    func body(content: Content) -> some View {
        if active && !EffectsMode.shared.isReduced {
            content.phaseAnimator([0.0, 1.0]) { view, phase in
                view.shadow(color: Theme.gold.opacity(0.3 + 0.6 * phase), radius: 5 + 9 * phase)
                    .scaleEffect(1 + 0.018 * phase)
            } animation: { _ in .easeInOut(duration: 0.6) }
        } else {
            content
        }
    }
}

private struct BenchButton: View {
    let fighter: Combatant
    let foe: Combatant
    var isEnabled: Bool
    var action: () -> Void

    var body: some View {
        // 牠打對手的倍率 vs 對手打牠的倍率
        let attack = BattleEngine.matchup(element: fighter.element, defender: foe).total
        let defend = BattleEngine.matchup(element: foe.element, defender: fighter).total
        let good = attack > defend, bad = attack < defend
        Button(action: action) {
            HStack(spacing: 7) {
                MonsterArtView(combatant: fighter)
                    .frame(width: 34, height: 34)
                    .grayscale(fighter.isFainted ? 1 : 0)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 3) {
                        Image(systemName: fighter.element.symbol)
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(fighter.element.color)
                        Text(fighter.name)
                            .font(AppFont.title(12))
                            .foregroundStyle(Theme.textPrimary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Spacer(minLength: 0)
                        if !fighter.isFainted, good || bad {
                            Image(systemName: good ? "arrowtriangle.up.fill" : "arrowtriangle.down.fill")
                                .font(.system(size: 8, weight: .black))
                                .foregroundStyle(good ? Theme.success : Theme.danger)
                        }
                    }
                    GeometryReader { proxy in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.black.opacity(0.45))
                            Capsule().fill(fighter.hpFraction > 0.35 ? Theme.success : Theme.danger)
                                .frame(width: proxy.size.width * fighter.hpFraction)
                        }
                    }
                    .frame(height: 4)
                }
            }
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.surface.opacity(0.85)))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.border, lineWidth: 1))
        }
        .buttonStyle(PressableStyle(scale: 0.95))
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.45)
        .accessibilityLabel(Text("換上\(fighter.name)"))
        .accessibilityHint(good ? Text("屬性對牠有利") : bad ? Text("屬性對牠不利") : Text(verbatim: ""))
    }
}

/// 招式按鈕：點一下出招，長按看說明（還不能用的招也看得到）
private struct MoveButton<Label: View>: View {
    let move: MoveInfo
    let tint: Color
    var isEnabled: Bool
    var action: () -> Void
    @ViewBuilder var label: Label
    @State private var showsDetail = false

    var body: some View {
        Button {
            // 長按放開時也會觸發按鈕，這時只看說明、不出招
            if !showsDetail { action() }
        } label: {
            label
        }
        .buttonStyle(PressableStyle(scale: 0.95))
        .disabled(!isEnabled)
        .simultaneousGesture(LongPressGesture(minimumDuration: 0.4).onEnded { _ in
            Haptics.soft()
            showsDetail = true
        })
        .popover(isPresented: $showsDetail, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Text(move.name).font(AppFont.title(17)).foregroundStyle(Theme.textPrimary)
                    Text(move.kind.tag)
                        .font(AppFont.title(11))
                        .foregroundStyle(tint)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(tint.opacity(0.18)))
                }
                Text(move.kind.detail)
                    .font(AppFont.ui(15))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(16)
            .frame(width: 280, alignment: .leading)
            .presentationCompactAdaptation(.popover)
            .presentationBackground(Theme.surfaceRaised)
            .preferredColorScheme(.dark)
        }
        .accessibilityHint(Text(move.kind.detail))
    }
}

// MARK: - 上方的小按鈕

/// 播放速度 1× → 2× → 3×
struct SpeedButton: View {
    @Binding var speed: Int

    var body: some View {
        Button {
            Haptics.selection()
            speed = speed >= 3 ? 1 : speed + 1
        } label: {
            Text(verbatim: "\(speed)×")
                .font(AppFont.number(14))
                .battlePill(active: speed > 1)
        }
        .buttonStyle(PressableStyle(scale: 0.9))
        .accessibilityLabel(Text("播放速度 \(speed) 倍"))
    }
}

struct AutoButton: View {
    @Binding var isOn: Bool

    var body: some View {
        Button {
            Haptics.selection()
            isOn.toggle()
        } label: {
            Text("自動")
                .font(AppFont.title(12))
                .battlePill(active: isOn)
        }
        .buttonStyle(PressableStyle(scale: 0.9))
        .accessibilityLabel(Text("自動戰鬥"))
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

private extension View {
    func battlePill(active: Bool) -> some View {
        self
            .foregroundStyle(active ? Theme.ink : Theme.textPrimary)
            .frame(width: 40, height: 40)
            .background(Circle().fill(active ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(Theme.surface.opacity(0.9))))
            .overlay(Circle().strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
    }
}

/// 解說列
struct BattleMessageBox: View {
    var message: String
    var symbol = "sparkle"

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Theme.gold)
                .padding(.top, 3)
            Text(message)
                .font(AppFont.story(16))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentTransition(.opacity)
                .animation(.easeOut(duration: 0.15), value: message)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(minHeight: 52, alignment: .topLeading)
        .glassCard(cornerRadius: 16)
        .padding(.bottom, 10)
    }
}

// MARK: - 開場

struct VersusSide {
    var name: String
    var subtitle: String?
    var color: Color
    var avatar: AnyView
    var team: [Combatant]
}

/// 斜切的 VS 開場：上下兩塊色塊對撞，中間 VS 砸下來
struct VersusIntro: View {
    let foe: VersusSide
    let me: VersusSide
    @State private var entered = false
    @State private var slammed = false

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            ZStack {
                Color.black.opacity(0.7)
                panel(foe, top: true, size: size)
                    .frame(width: size.width, height: size.height)
                    .offset(x: entered ? 0 : size.width * 1.2)
                panel(me, top: false, size: size)
                    .frame(width: size.width, height: size.height)
                    .offset(x: entered ? 0 : -size.width * 1.2)

                // 中間的斜線
                Rectangle()
                    .fill(LinearGradient(colors: [.clear, Theme.goldLight, .white, Theme.goldLight, .clear], startPoint: .leading, endPoint: .trailing))
                    .frame(width: size.width * 1.5, height: 4)
                    .rotationEffect(.degrees(-14))
                    .scaleEffect(x: entered ? 1 : 0)
                    .shadow(color: Theme.gold, radius: 12)

                Text(verbatim: "VS")
                    .font(.system(size: 92, weight: .black, design: .rounded).italic())
                    .foregroundStyle(Theme.goldGradient)
                    .battleOutline(width: 3)
                    .shadow(color: Theme.gold, radius: 20)
                    .scaleEffect(slammed ? 1 : 3.4)
                    .opacity(slammed ? 1 : 0)
            }
            // 斜線比畫面寬，每一層都要鎖住尺寸，不然會被撐開、內容跑到旁邊
            .frame(width: size.width, height: size.height)
            .clipped()
            .battleShake(trigger: slammed ? 1 : 0, amplitude: EffectsMode.shared.isReduced ? 0 : 15)
        }
        .ignoresSafeArea()
        .onAppear {
            withAnimation(.spring(duration: 0.42, bounce: 0.18)) { entered = true }
            withAnimation(.spring(duration: 0.24, bounce: 0.3).delay(0.36)) { slammed = true }
        }
    }

    private func panel(_ side: VersusSide, top: Bool, size: CGSize) -> some View {
        SlantedHalf(top: top)
            .fill(LinearGradient(
                colors: [side.color.mix(with: Theme.bgTop, by: 0.28), side.color.mix(with: Theme.bgTop, by: 0.74)],
                startPoint: top ? .topTrailing : .bottomLeading, endPoint: top ? .bottomLeading : .topTrailing
            ))
            .overlay {
                VStack(spacing: 14) {
                    HStack(spacing: 14) {
                        side.avatar
                        VStack(alignment: .leading, spacing: 2) {
                            Text(side.name)
                                .font(AppFont.display(30))
                                .foregroundStyle(.white)
                                .battleOutline(width: 1.4)
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                            if let subtitle = side.subtitle {
                                Text(subtitle)
                                    .font(AppFont.story(15))
                                    .foregroundStyle(.white.opacity(0.85))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.7)
                            }
                        }
                    }
                    HStack(spacing: 6) {
                        ForEach(side.team) { member in
                            MonsterArtView(combatant: member)
                                .scaleEffect(x: top ? 1 : -1)
                                .frame(width: 86, height: 86)
                        }
                    }
                }
                .padding(.horizontal, 20)
                .position(x: size.width / 2, y: size.height * (top ? 0.25 : 0.77))
            }
    }
}

private struct SlantedHalf: Shape {
    var top: Bool
    func path(in rect: CGRect) -> Path {
        // 和中間斜線同樣傾斜 14 度
        let rise = rect.width / 2 * tan(14 * Double.pi / 180)
        var path = Path()
        if top {
            path.move(to: CGPoint(x: 0, y: 0))
            path.addLine(to: CGPoint(x: rect.maxX, y: 0))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY - rise))
            path.addLine(to: CGPoint(x: 0, y: rect.midY + rise))
        } else {
            path.move(to: CGPoint(x: 0, y: rect.midY + rise))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY - rise))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: 0, y: rect.maxY))
        }
        path.closeSubpath()
        return path
    }
}
