import SwiftUI
import Pow

// MARK: - 背景（跟著震動、衝擊波、鏡頭一起動）

struct BattleBackdrop: View {
    let director: BattleDirector
    var imageName: String
    /// 放大一點，震動時才不會露出黑邊
    var zoom = 1.08
    /// 往上推多少（佔畫面高度）：擂台畫得比較低的背景用，物靈的腳才會踩在台上
    var lift = 0.0

    var body: some View {
        GeometryReader { proxy in
            let center = director.layout.global(director.shockSide)
            let focus = director.layout.global(director.cameraSide)
            SceneBackdrop(imageName: imageName, dim: 0.25)
                .scaleEffect(zoom)
                .offset(y: -proxy.size.height * lift)
                .shockwave(trigger: director.shockCount, center: center, power: director.shockPower)
                .battleShake(trigger: director.shakeCount, amplitude: director.shakeAmplitude * 0.45)
                .scaleEffect(director.cameraScale, anchor: UnitPoint(
                    x: focus.x / max(1, proxy.size.width), y: focus.y / max(1, proxy.size.height)
                ))
        }
        .overlay {
            LinearGradient(colors: [.clear, Theme.bgTop.opacity(0.9)], startPoint: .center, endPoint: .bottom)
        }
        .overlay { Color.black.opacity(director.dim) }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - 戰場

/// 戰場：兩隻物靈、血條、特效、傷害數字。`card` 讓各種對戰放自己的血條樣式。
struct BattleStage<Card: View>: View {
    let director: BattleDirector
    @ViewBuilder var card: (BattleSide, Combatant) -> Card

    var body: some View {
        GeometryReader { proxy in
            let layout = StageLayout(size: proxy.size, origin: proxy.frame(in: .global).origin)
            ZStack {
                ForEach([BattleSide.opponent, .player], id: \.self) { side in
                    if let fighter = director.fighter(side) {
                        FighterSprite(fighter: fighter, side: side, pose: director.pose(side), frozen: director.frozen)
                            .frame(width: layout.spriteSize(side), height: layout.spriteSize(side))
                            .position(layout.center(side))
                    }
                }

                VFXCanvas(director: director)

                VStack(spacing: 0) {
                    if let foe = director.fighter(.opponent) {
                        card(.opponent, foe)
                            .frame(maxWidth: layout.size.width * 0.54)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    Spacer(minLength: 0)
                    if let mine = director.fighter(.player) {
                        card(.player, mine)
                            .frame(maxWidth: layout.size.width * 0.52)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                }
                .padding(.top, 6)
                .padding(.bottom, 12)
                // 最後一擊推近時，血條會跟著放大跑到畫面外，先淡掉
                .opacity(director.cameraScale > 1 ? 0 : 1)

                ForEach(director.numbers) { number in
                    DamageNumberView(number: number)
                        .position(
                            x: layout.center(number.side).x + number.shift.width,
                            y: layout.center(number.side).y - layout.spriteSize(number.side) * 0.3 + number.shift.height
                        )
                }
                if let combo = director.combo, combo.count > 1 {
                    ComboCounter(count: combo.count)
                        .position(x: layout.center(combo.side).x + (combo.side == .player ? 84 : -96), y: layout.center(combo.side).y - 24)
                        .transition(.scale(scale: 0.4).combined(with: .opacity))
                }
            }
            .battleShake(trigger: director.shakeCount, amplitude: director.shakeAmplitude)
            .scaleEffect(director.cameraScale, anchor: layout.anchor(director.cameraSide))
            .onAppear { director.layout = layout }
            .onChange(of: layout) { _, new in director.layout = new }
        }
        .frame(minHeight: 300, maxHeight: 440)
    }
}

/// 全螢幕的演出：閃光、必殺、K.O.
struct BattleOverlay: View {
    let director: BattleDirector

    var body: some View {
        ZStack {
            // 只亮一瞬間就退，不能蓋住命中的那一格
            let flash = director.flash
            flash.color
                .ignoresSafeArea()
                .keyframeAnimator(initialValue: 0.0, trigger: flash.count) { view, value in
                    view.opacity(value)
                } keyframes: { _ in
                    KeyframeTrack {
                        MoveKeyframe(flash.opacity)
                        LinearKeyframe(flash.opacity * 0.45, duration: 0.07)
                        CubicKeyframe(0.0, duration: 0.3)
                    }
                }
            if let cut = director.cutIn {
                UltimateCutInView(cut: cut)
                    .id(cut.id)
                    .transition(.opacity)
            }
            if director.showsKO {
                KOBanner().transition(.scale(scale: 2.4).combined(with: .opacity))
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - 戰場上的物靈

struct FighterSprite: View {
    let fighter: Combatant
    let side: BattleSide
    let pose: FighterPose
    /// 命中停頓：連呼吸起伏都要停住
    var frozen: Bool

    var body: some View {
        let color = fighter.element.color
        ZStack {
            // 地台
            Ellipse()
                .fill(RadialGradient(colors: [color.opacity(0.55), color.opacity(0.05)], center: .center, startRadius: 0, endRadius: 90))
                .overlay(Ellipse().strokeBorder(color.opacity(0.5), lineWidth: 1.5))
                .frame(height: 38)
                .frame(maxHeight: .infinity, alignment: .bottom)
                .offset(y: 6)
            GlowPulse(color: color)
                .opacity(0.45)
            // 影子跟著身體左右移動、跳起來時變小
            Ellipse()
                .fill(.black.opacity(0.4))
                .frame(width: 84, height: 14)
                .blur(radius: 4)
                .scaleEffect(max(0.5, 1 - abs(pose.offset.height) / 260))
                .frame(maxHeight: .infinity, alignment: .bottom)
                .offset(x: pose.offset.width, y: pose.offset.height * 0.75 - 6)
                .opacity(pose.opacity)

            IdleMotion(paused: frozen || fighter.isFainted, phase: side == .player ? 0 : 1.7) {
                MonsterArtView(combatant: fighter)
            }
            .padding(.bottom, 12)
            .scaleEffect(x: side == .player ? -1 : 1)
            .hitFlash(white: pose.white, tint: pose.tintColor, amount: pose.tint)
            .glitch(amount: pose.glitch)
            .scaleEffect(x: pose.scaleX, y: pose.scaleY, anchor: .bottom)
            .rotationEffect(.degrees(pose.rotation), anchor: .bottom)
            .offset(pose.offset)
            .opacity(pose.opacity)
            .id(fighter.id)

            StatusAura(fighter: fighter, paused: frozen)
                .offset(pose.offset)
        }
    }
}

/// 待機時的呼吸起伏。用時間軸驅動，命中停頓時才能真的停在那一格。
private struct IdleMotion<Content: View>: View {
    var paused: Bool
    var phase: Double
    @ViewBuilder var content: Content

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: paused || EffectsMode.shared.isReduced)) { timeline in
            let wave = sin(timeline.date.timeIntervalSinceReferenceDate * 2.4 + phase)
            content
                .scaleEffect(x: 1 - 0.014 * wave, y: 1 + 0.02 * wave, anchor: .bottom)
                .offset(y: -2 - 2 * wave)
        }
    }
}

// MARK: - 血條卡

/// 血條會先扣到新數值，後面留一條白色殘影慢半拍跟上，看得出這一下打掉多少。
struct HPCard: View {
    let combatant: Combatant
    var isPlayer: Bool
    @State private var ghost = 1.0

    var body: some View {
        let fraction = combatant.hpFraction
        let barColor: Color = fraction > 0.5 ? Theme.success : fraction > 0.2 ? Element.thunder.color : Theme.danger
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Image(systemName: combatant.element.symbol)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(combatant.element.color)
                Text(combatant.name)
                    .font(AppFont.title(15))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 2)
                Text(verbatim: "Lv \(combatant.level)")
                    .font(AppFont.number(11, weight: .bold))
                    .foregroundStyle(Theme.textSecondary)
            }
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.black.opacity(0.55))
                    Capsule()
                        .fill(Color.white.opacity(0.85))
                        .frame(width: proxy.size.width * max(ghost, fraction))
                    Capsule()
                        .fill(LinearGradient(colors: [barColor.mix(with: .white, by: 0.35), barColor], startPoint: .top, endPoint: .bottom))
                        .frame(width: proxy.size.width * fraction)
                }
                .clipShape(Capsule())
                .overlay(Capsule().strokeBorder(.white.opacity(0.18), lineWidth: 1))
            }
            .frame(height: 10)
            .modifier(LowHPPulse(active: fraction > 0 && fraction <= 0.2))

            EnergyBar(energy: combatant.energy)

            HStack(spacing: 4) {
                ForEach(combatant.statuses, id: \.kind) { status in
                    StatusBadge(status: status)
                }
                if combatant.charged {
                    Image(systemName: "bolt.batteryblock.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Color(hex: 0x8CF5FF))
                        .transition(.scale)
                        .accessibilityLabel(Text("超頻"))
                }
                Spacer(minLength: 0)
                if isPlayer {
                    Text(verbatim: "\(max(0, combatant.hp)) / \(combatant.maxHP)")
                        .font(AppFont.number(12, weight: .semibold))
                        .foregroundStyle(Theme.textSecondary)
                        .contentTransition(.numericText())
                }
            }
            .frame(height: 18)
        }
        .padding(.horizontal, 12)
        .padding(.top, 9)
        .padding(.bottom, 6)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.surface.opacity(0.88)))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(combatant.element.color.opacity(0.45), lineWidth: 1))
        .shadow(color: .black.opacity(0.35), radius: 8, y: 4)
        .onAppear { ghost = fraction }
        .onChange(of: combatant.id) { ghost = combatant.hpFraction }
        .onChange(of: fraction) { old, new in
            if new < old {
                withAnimation(.easeOut(duration: 0.5).delay(0.4)) { ghost = new }
            } else {
                ghost = new
            }
        }
    }
}

/// 必殺能量條：集滿時發光
struct EnergyBar: View {
    var energy: Int

    var body: some View {
        let fraction = min(1, Double(energy) / Double(BattleRules.maxEnergy))
        let ready = fraction >= 1
        HStack(spacing: 5) {
            Image(systemName: "sparkles")
                .font(.system(size: 9, weight: .black))
                .foregroundStyle(ready ? Theme.goldLight : Theme.textTertiary)
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.black.opacity(0.5))
                    Capsule()
                        .fill(ready ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(LinearGradient(colors: [Color(hex: 0x6F7BFF), Color(hex: 0xB794FF)], startPoint: .leading, endPoint: .trailing)))
                        .frame(width: proxy.size.width * fraction)
                }
            }
            .frame(height: 5)
            .shadow(color: ready ? Theme.gold : .clear, radius: 5)
        }
        .accessibilityElement()
        .accessibilityLabel(Text("必殺能量"))
        .accessibilityValue(Text(verbatim: "\(energy)%"))
    }
}

private struct StatusBadge: View {
    let status: StatusEffect

    var body: some View {
        HStack(spacing: 2) {
            Image(systemName: status.kind.symbol).font(.system(size: 9, weight: .bold))
            Text(verbatim: "\(status.turns)").font(AppFont.number(10))
        }
        .foregroundStyle(status.kind.color)
        .padding(.horizontal, 5)
        .frame(height: 17)
        .background(Capsule().fill(status.kind.color.opacity(0.2)))
        .overlay(Capsule().strokeBorder(status.kind.color.opacity(0.6), lineWidth: 0.8))
        .transition(.scale.combined(with: .opacity))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(status.kind.name)，剩 \(status.turns) 回合"))
    }
}

private struct LowHPPulse: ViewModifier {
    var active: Bool
    func body(content: Content) -> some View {
        if active && !EffectsMode.shared.isReduced {
            content.phaseAnimator([0.0, 1.0]) { view, phase in
                view.shadow(color: Theme.danger.opacity(phase), radius: 6)
                    .brightness(phase * 0.12)
            } animation: { _ in .easeInOut(duration: 0.45) }
        } else {
            content
        }
    }
}

// MARK: - 傷害數字

private struct DamageNumberView: View {
    let number: DamageNumber
    @State private var landed = false
    @State private var leaving = false

    private var size: CGFloat {
        switch number.style {
        case .critical: 50
        case .strong: 42
        case .normal, .heal: 34
        case .weak: 26
        case .minor: 22
        }
    }

    var body: some View {
        VStack(spacing: -4) {
            if let caption = number.caption {
                Text(caption)
                    .font(AppFont.display(20))
                    .foregroundStyle(Theme.goldLight)
                    .battleOutline(width: 1.6)
                    .rotationEffect(.degrees(-7))
            }
            Text(verbatim: number.text)
                .font(.system(size: size, weight: .black, design: .rounded).italic())
                .foregroundStyle(LinearGradient(colors: [.white, number.color], startPoint: .top, endPoint: .bottom))
                .battleOutline(width: size > 30 ? 2.4 : 1.6)
        }
        .fixedSize()
        .scaleEffect(landed ? 1 : 1.9)
        .opacity(leaving ? 0 : landed ? 1 : 0)
        .offset(y: leaving ? -58 : landed ? -14 : 0)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear {
            withAnimation(.spring(duration: 0.24, bounce: 0.5)) { landed = true }
            withAnimation(.easeIn(duration: 0.45).delay(0.6)) { leaving = true }
        }
    }
}

private struct ComboCounter: View {
    var count: Int

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(verbatim: "\(count)")
                .font(.system(size: 46, weight: .black, design: .rounded).italic())
                .contentTransition(.numericText())
            Text(verbatim: "HIT")
                .font(.system(size: 19, weight: .black, design: .rounded).italic())
        }
        .foregroundStyle(Theme.goldGradient)
        .battleOutline(width: 2)
        .rotationEffect(.degrees(-6))
        .fixedSize()
        .accessibilityHidden(true)
    }
}

private struct KOBanner: View {
    var body: some View {
        Text(verbatim: "K.O.")
            .font(.system(size: 104, weight: .black, design: .rounded).italic())
            .foregroundStyle(LinearGradient(colors: [.white, Theme.goldLight, Color(hex: 0xFF7A3D)], startPoint: .top, endPoint: .bottom))
            .battleOutline(width: 4)
            .shadow(color: Theme.gold, radius: 24)
            .rotationEffect(.degrees(-7))
    }
}

// MARK: - 著色器與震動

extension View {
    /// 粗外框字
    func battleOutline(width: CGFloat, color: Color = Theme.ink) -> some View {
        self
            .shadow(color: color, radius: 0, x: width, y: 0)
            .shadow(color: color, radius: 0, x: -width, y: 0)
            .shadow(color: color, radius: 0, x: 0, y: width)
            .shadow(color: color, radius: 0, x: 0, y: -width)
    }

    func hitFlash(white: Double, tint: Color, amount: Double) -> some View {
        modifier(HitFlashModifier(white: white, amount: amount, tint: tint))
    }

    func glitch(amount: Double) -> some View { modifier(GlitchModifier(amount: amount)) }

    func battleShake(trigger: Int, amplitude: CGFloat) -> some View {
        keyframeAnimator(initialValue: 1.0, trigger: trigger) { view, progress in
            view.modifier(ShakeEffect(progress: progress, amplitude: amplitude))
        } keyframes: { _ in
            KeyframeTrack {
                MoveKeyframe(0.0)
                LinearKeyframe(1.0, duration: 0.42)
            }
        }
    }

    func shockwave(trigger: Int, center: CGPoint, power: CGFloat) -> some View {
        keyframeAnimator(initialValue: 1.0, trigger: trigger) { view, progress in
            view.distortionEffect(
                ShaderLibrary.shockwave(.float2(center), .float(progress * 460), .float(70), .float(power * (1 - progress))),
                maxSampleOffset: CGSize(width: 40, height: 40),
                isEnabled: progress < 1
            )
        } keyframes: { _ in
            KeyframeTrack {
                MoveKeyframe(0.0)
                CubicKeyframe(1.0, duration: 0.6)
            }
        }
    }
}

private struct ShakeEffect: GeometryEffect {
    var progress: Double
    var amplitude: CGFloat

    func effectValue(size: CGSize) -> ProjectionTransform {
        guard progress < 1, amplitude > 0 else { return ProjectionTransform() }
        let decay = amplitude * pow(1 - progress, 2)
        let x = decay * cos(progress * 41)
        let y = decay * 0.75 * cos(progress * 53 + 0.8)
        let angle = decay * 0.0011 * sin(progress * 37)
        let transform = CGAffineTransform(translationX: size.width / 2 + x, y: size.height / 2 + y)
            .rotated(by: angle)
            .translatedBy(x: -size.width / 2, y: -size.height / 2)
        return ProjectionTransform(transform)
    }
}

private struct HitFlashModifier: ViewModifier, Animatable {
    var white: Double
    var amount: Double
    var tint: Color

    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(white, amount) }
        set { white = newValue.first; amount = newValue.second }
    }

    func body(content: Content) -> some View {
        content.colorEffect(
            ShaderLibrary.hitFlash(.float(white), .color(tint), .float(amount)),
            isEnabled: white > 0.001 || amount > 0.001
        )
    }
}

private struct GlitchModifier: ViewModifier {
    var amount: Double

    func body(content: Content) -> some View {
        TimelineView(.animation(paused: amount <= 0)) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1000)
            content.layerEffect(
                ShaderLibrary.chromaticGlitch(.float(amount), .float(time)),
                maxSampleOffset: CGSize(width: 40, height: 0),
                isEnabled: amount > 0
            )
        }
    }
}
