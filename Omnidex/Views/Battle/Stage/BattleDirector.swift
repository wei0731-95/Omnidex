import SwiftUI

/// 戰場的座標：兩隻物靈站在哪裡。角色、特效、鏡頭都用同一份，才會對得準。
struct StageLayout: Equatable {
    var size = CGSize(width: 370, height: 400)
    /// 戰場左上角在整個畫面的位置（背景的衝擊波、鏡頭要用）
    var origin = CGPoint.zero

    func spriteSize(_ side: BattleSide) -> CGFloat {
        side == .player ? min(size.width * 0.48, size.height * 0.45) : min(size.width * 0.41, size.height * 0.38)
    }

    func center(_ side: BattleSide) -> CGPoint {
        let half = spriteSize(side) / 2
        return side == .player
            ? CGPoint(x: half + 2, y: size.height - half - 6)
            : CGPoint(x: size.width - half - 8, y: half + 26)
    }

    func global(_ side: BattleSide) -> CGPoint {
        let c = center(side)
        return CGPoint(x: origin.x + c.x, y: origin.y + c.y)
    }

    func anchor(_ side: BattleSide) -> UnitPoint {
        let c = center(side)
        return UnitPoint(x: c.x / max(1, size.width), y: c.y / max(1, size.height))
    }
}

/// 物靈的姿勢：壓扁拉長、位移、閃白都在這裡
struct FighterPose: Equatable {
    var offset = CGSize.zero
    var scaleX = 1.0
    var scaleY = 1.0
    var rotation = 0.0
    var white = 0.0
    var tint = 0.0
    var tintColor = Color(hex: 0xFF5A5A)
    var glitch = 0.0
    var opacity = 1.0
}

struct DamageNumber: Identifiable {
    enum Style { case normal, strong, weak, critical, heal, minor }
    let id = UUID()
    var side: BattleSide
    var text: String
    var caption: String?
    var style: Style
    var color: Color
    var shift: CGSize
}

struct UltimateCut: Identifiable {
    let id = UUID()
    var side: BattleSide
    var fighter: Combatant
    var name: String
}

struct ScreenFlash: Equatable {
    var color = Color.white
    var opacity = 0.0
    /// 每閃一次加一，畫面靠它重新播放
    var count = 0
}

/// 對戰導演：把引擎算好的事件排成有節奏的演出。
///
/// 所有對戰（NPC、好友、挑戰塔、內鬥）共用。引擎只管規則，這裡只管「怎麼演」：
/// 蓄力 → 衝出去／發射 → 命中停頓 → 閃白、震動、擊退 → 收招。
@MainActor
@Observable
final class BattleDirector {
    // 畫面讀的狀態
    private(set) var state: BattleSnapshot?
    private(set) var poses: [BattleSide: FighterPose] = [.player: FighterPose(), .opponent: FighterPose()]
    private(set) var numbers: [DamageNumber] = []
    private(set) var effects: [ActiveVFX] = []
    private(set) var combo: (side: BattleSide, count: Int)?
    private(set) var cutIn: UltimateCut?
    private(set) var showsKO = false
    private(set) var flash = ScreenFlash()
    private(set) var dim = 0.0
    private(set) var frozen = false
    private(set) var shakeCount = 0
    private(set) var shakeAmplitude: CGFloat = 0
    private(set) var shockCount = 0
    private(set) var shockSide = BattleSide.opponent
    private(set) var shockPower: CGFloat = 0
    private(set) var cameraScale = 1.0
    private(set) var cameraSide = BattleSide.opponent
    var message = ""

    // 設定
    @ObservationIgnored var layout = StageLayout()
    /// 訊息裡怎麼稱呼每一邊（「對手的 X」「紅角 X」）
    @ObservationIgnored var displayName: (BattleSide, Combatant) -> String = { _, fighter in fighter.name }
    /// 換人時的台詞
    @ObservationIgnored var entryLine: (BattleSide, Combatant) -> String = { _, fighter in
        String(localized: "上吧，\(fighter.name)！")
    }
    /// 播放倍率（1～3）
    @ObservationIgnored var speed = 1.0 { didSet { applyRate() } }
    /// 直接看結果：後面的演出全部略過
    private(set) var skipping = false

    @ObservationIgnored private var slow = 1.0 { didSet { applyRate() } }
    @ObservationIgnored private var lastMove: (side: BattleSide, move: MoveInfo)?
    @ObservationIgnored private var trauma = 0.0
    @ObservationIgnored private var traumaDate = Date.distantPast
    @ObservationIgnored private var numberLane = 0

    // 特效用的時鐘：命中停頓時停住、慢動作時變慢、加速時變快
    @ObservationIgnored private var clockBase = 0.0
    @ObservationIgnored private var clockDate = Date.now
    @ObservationIgnored private var clockRate = 1.0
    @ObservationIgnored private var sweeping = false

    /// 省電模式或「減少動態效果」：不震動、不閃光、粒子減量
    var isReduced: Bool { EffectsMode.shared.isReduced || UIAccessibility.isReduceMotionEnabled }

    func fighter(_ side: BattleSide) -> Combatant? { state?.active(side) }
    func pose(_ side: BattleSide) -> FighterPose { poses[side] ?? FighterPose() }
    func name(_ side: BattleSide) -> String {
        guard let fighter = fighter(side) else { return "" }
        return displayName(side, fighter)
    }

    // MARK: 開始、結束

    func reset(to snapshot: BattleSnapshot) {
        state = snapshot
        poses = [.player: FighterPose(), .opponent: FighterPose()]
        numbers = []
        effects = []
        combo = nil
        cutIn = nil
        showsKO = false
        dim = 0
        cameraScale = 1
        skipping = false
        slow = 1
        lastMove = nil
        trauma = 0
        setFrozen(false)
        SoundFX.shared.prepare(SoundFX.Effect.battleSet)
        BattleHaptics.shared.prepare()
    }

    func skip() {
        skipping = true
        setFrozen(false)
        slow = 1
        cutIn = nil
        effects = []
        combo = nil
    }

    /// 直接跳到某個戰況（略過演出之後）
    func jump(to snapshot: BattleSnapshot) {
        withAnimation(.spring(duration: 0.4)) {
            state = snapshot
            dim = 0
            cameraScale = 1
            for side in [BattleSide.player, .opponent] {
                poses[side] = snapshot.active(side).isFainted ? Self.fallenPose(side) : FighterPose()
            }
        }
    }

    /// 一回合演完後對齊引擎：鐵壁解除、狀態剩幾回合這類變化沒有自己的事件
    func sync(to snapshot: BattleSnapshot) {
        guard !skipping else { return }
        withAnimation(.easeOut(duration: 0.2)) { state = snapshot }
    }

    /// 打到回合上限時，輸的那隻還站著，補一個倒下
    func knockDown(_ side: BattleSide) {
        withAnimation(.easeIn(duration: 0.5)) { poses[side] = Self.fallenPose(side) }
    }

    func play(_ steps: [BattleStep]) async {
        for (index, step) in steps.enumerated() {
            if Task.isCancelled { return }
            if skipping { break }
            await perform(step, rest: steps[(index + 1)...])
        }
        if skipping, let last = steps.last { jump(to: last.state) }
        withAnimation(.easeOut(duration: 0.2)) { combo = nil }
    }

    /// 照播放速度縮短的停頓；按了「直接看結果」就不停
    func wait(_ seconds: Double) async {
        guard !skipping, !Task.isCancelled else { return }
        try? await Task.sleep(for: .seconds(seconds / (speed * slow)))
    }

    // MARK: 每個事件怎麼演

    private func perform(_ step: BattleStep, rest: ArraySlice<BattleStep>) async {
        switch step.event {
        case .move(let side, let move):
            await windUp(side: side, move: move, state: step.state)

        case .hit(let target, let damage, let multiplier, let weakness, let critical, let guarded, let hit, let count):
            let lethal = rest.first?.event == .faint(side: target)
            let final = lethal && rest.contains { if case .finished = $0.event { true } else { false } }
            await strike(
                target: target, damage: damage, multiplier: multiplier, weakness: weakness, critical: critical,
                guarded: guarded, hit: hit, count: count, lethal: lethal, final: final, state: step.state
            )

        case .heal(let side, let amount, let cause):
            await heal(side: side, amount: amount, cause: cause, state: step.state)

        case .selfDamage(let side, let amount, let cause):
            await selfDamage(side: side, amount: amount, cause: cause, state: step.state)

        case .statusApplied(let side, let status):
            withAnimation(spring(0.3)) { state = step.state }
            add(.statusBurst(status), at: side, duration: 0.8)
            SoundFX.shared.play(.status)
            message = status.appliedLine(name(side))
            await wait(0.65)

        case .statusEnded:
            withAnimation(spring(0.3)) { state = step.state }

        case .cleansed(let side):
            withAnimation(spring(0.3)) { state = step.state }
            add(.cleanse, at: side, duration: 0.8)
            message = String(localized: "\(name(side))的異常狀態全部解除了！")
            await wait(0.55)

        case .guardUp(let side, let success):
            state = step.state
            if success {
                add(.shield, at: side, duration: 0.9)
                SoundFX.shared.play(.guardUp)
                BattleHaptics.shared.play(.guardUp)
                message = String(localized: "\(name(side))架起了鐵壁！")
            } else {
                message = String(localized: "連續架盾被看穿了！")
            }
            await wait(0.45)

        case .charged(let side):
            withAnimation(spring(0.3)) { state = step.state }
            add(.charge, at: side, duration: 0.9)
            SoundFX.shared.play(.charge)
            BattleHaptics.shared.play(.jab(0.5))
            glitch(side, amount: 9)
            message = String(localized: "\(name(side))正在超頻，下一招威力大增！")
            await wait(0.85)

        case .paralyzed(let side):
            state = step.state
            add(.statusBurst(.paralysis), at: side, duration: 0.7)
            SoundFX.shared.play(.cast(.thunder), volume: 0.8)
            BattleHaptics.shared.play(.jab(0.5))
            glitch(side, amount: 6)
            message = String(localized: "\(name(side))全身麻痺，動不了！")
            await wait(0.85)

        case .ultimateReady(let side):
            withAnimation(spring(0.35)) { state = step.state }
            add(.ready, at: side, duration: 0.9)
            SoundFX.shared.play(.energyReady, volume: 0.8)
            await wait(0.25)

        case .faint(let side):
            await fall(side: side, state: step.state)

        case .switched(let side, _):
            // 先收回，再換人
            withAnimation(.easeIn(duration: scaled(0.2))) {
                poses[side]?.scaleX = 0.1
                poses[side]?.scaleY = 0.1
                poses[side]?.white = 1
                poses[side]?.opacity = 0
            }
            await wait(0.24)
            await enter(side: side, state: step.state)

        case .sendOut(let side, _):
            await enter(side: side, state: step.state)

        case .finished:
            withAnimation(spring(0.35, bounce: 0.45)) { showsKO = true }
            await wait(1.0)
            withAnimation(.easeOut(duration: 0.3)) {
                showsKO = false
                cameraScale = 1
                dim = 0
            }
        }
    }

    // MARK: 出招

    private func windUp(side: BattleSide, move: MoveInfo, state newState: BattleSnapshot) async {
        lastMove = (side, move)
        numberLane = 0
        withAnimation(.easeOut(duration: 0.2)) { combo = nil }
        withAnimation(spring(0.3)) { state = newState }
        message = String(localized: "\(name(side))使用了「\(move.name)」！")

        switch move.kind {
        case .ultimate(let element):
            await playCutIn(side: side, name: move.name)
            castPose(side)
            add(.cast(element), at: side, duration: 0.45)
            SoundFX.shared.play(.cast(element))
            await wait(0.3)

        case .elemental(let element):
            castPose(side)
            add(.cast(element), at: side, duration: 0.4)
            SoundFX.shared.play(.cast(element), volume: 0.85)
            await wait(0.32)

        case .technique(let material):
            guard move.kind.isAttack, material != .metal else {
                await wait(0.3)
                return
            }
            // 往後縮一下再衝出去，這一步決定了力道
            withAnimation(.easeOut(duration: scaled(0.16))) {
                poses[side]?.offset = CGSize(width: -14 * direction(side), height: 6 * direction(side))
                poses[side]?.scaleX = 1.08
                poses[side]?.scaleY = 0.9
            }
            await wait(0.24)

        case .recover:
            await wait(0.3)
        }
    }

    private func playCutIn(side: BattleSide, name: String) async {
        guard let fighter = fighter(side) else { return }
        SoundFX.shared.play(.ultimate)
        BattleHaptics.shared.play(.ultimateCharge)
        withAnimation(.easeOut(duration: scaled(0.18))) {
            dim = 0.55
            cutIn = UltimateCut(side: side, fighter: fighter, name: name)
        }
        await wait(speed > 1 ? 0.95 : 1.15)
        withAnimation(.easeIn(duration: scaled(0.16))) { cutIn = nil }
        await wait(0.14)
    }

    private func castPose(_ side: BattleSide) {
        withAnimation(.easeOut(duration: scaled(0.16))) {
            poses[side]?.scaleX = 0.94
            poses[side]?.scaleY = 1.08
            poses[side]?.offset = CGSize(width: 0, height: -8)
        }
        withAnimation(spring(0.35, bounce: 0.5).delay(scaled(0.2))) {
            poses[side]?.scaleX = 1
            poses[side]?.scaleY = 1
            poses[side]?.offset = .zero
        }
    }

    private func strike(
        target: BattleSide, damage: Int, multiplier: Double, weakness: Bool, critical: Bool, guarded: Bool,
        hit: Int, count: Int, lethal: Bool, final: Bool, state newState: BattleSnapshot
    ) async {
        let attacker = target.other
        let kind = lastMove?.move.kind ?? .technique(.plastic)
        let maxHP = Double(max(1, newState.active(target).maxHP))
        let force = min(1, Double(damage) / maxHP * 2.2)
        var isUltimate = false
        var element: Element?

        // 1. 飛過去
        switch kind {
        case .elemental(let e), .ultimate(let e):
            element = e
            if case .ultimate = kind { isUltimate = true }
            let travel = ActiveVFX.travelTime(e) * (isUltimate ? 1.25 : 1)
            add(.projectile(e, ultimate: isUltimate), at: target, duration: travel)
            await wait(travel)
        case .technique, .recover:
            if hit == 1 {
                SoundFX.shared.play(.dash)
                withAnimation(.easeIn(duration: scaled(0.11))) { poses[attacker]?.offset = lungeOffset(attacker, reach: 0.62) }
                poses[attacker]?.scaleX = 1.1
                poses[attacker]?.scaleY = 0.94
                await wait(0.11)
            } else {
                // 連擊：貼著對手左右開弓
                let swing = hit.isMultiple(of: 2) ? 1.0 : -1.0
                withAnimation(.easeOut(duration: scaled(0.06))) {
                    poses[attacker]?.offset = lungeOffset(attacker, reach: 0.5)
                    poses[attacker]?.rotation = 14 * swing
                }
                await wait(0.07)
                withAnimation(.easeIn(duration: scaled(0.05))) {
                    poses[attacker]?.offset = lungeOffset(attacker, reach: 0.66)
                    poses[attacker]?.rotation = -8 * swing
                }
                await wait(0.05)
            }
        }
        guard !skipping else { return }

        // 2. 打中的那一瞬間
        let strong = multiplier > 1 || weakness
        withAnimation(.easeOut(duration: scaled(0.18))) { state = newState }
        poses[target]?.white = 1
        poses[target]?.scaleX = 1.14
        poses[target]?.scaleY = 0.86
        let direction = direction(attacker)
        poses[target]?.offset = CGSize(width: 6 * direction, height: -3 * direction)

        add(.impact(element, force: force, critical: critical, ultimate: isUltimate), at: target, duration: isUltimate ? 1.1 : 0.75)
        if case .technique(let material) = kind {
            add(material == .paperWood ? .slash(hit) : .material(material), at: target, duration: material == .fabric || material == .plant ? 1.0 : 0.7)
        }
        if guarded { add(.shield, at: target, duration: 0.6) }
        showNumber(target: target, damage: damage, multiplier: multiplier, weakness: weakness, critical: critical, guarded: guarded)
        if count > 1 {
            withAnimation(.spring(duration: 0.18, bounce: 0.5)) { combo = (target, hit) }
        }
        playImpactSound(kind: kind, critical: critical, strong: strong, guarded: guarded, hit: hit, count: count, final: final)
        if final {
            BattleHaptics.shared.play(.knockout)
        } else if isUltimate {
            BattleHaptics.shared.play(.ultimateImpact)
        } else if critical {
            BattleHaptics.shared.play(.critical)
        } else if strong || force > 0.6 {
            BattleHaptics.shared.play(.heavy)
        } else {
            BattleHaptics.shared.play(.jab(0.45 + force * 0.5))
        }
        if case .technique(.electronic) = kind { glitch(target, amount: 8) }
        if element == .thunder || element == .dark { glitch(target, amount: isUltimate ? 14 : 7) }
        if isUltimate {
            screenFlash(.white, 0.85)
        } else if critical {
            screenFlash(.white, 0.45)
        } else if element == .thunder {
            screenFlash(Element.thunder.color, 0.35)
        }
        shake(force: force + (critical ? 0.25 : 0) + (isUltimate ? 0.6 : 0))
        if isUltimate || critical || force > 0.55 { shock(at: target, power: isUltimate ? 34 : 18) }

        // 3. 命中停頓：兩邊一起定格
        let stop = final || isUltimate ? 0.22 : critical || multiplier > 1 || lethal ? 0.12 : count > 1 ? 0.045 : 0.07
        await hitStop(stop)

        // 最後一擊：放慢、鏡頭推近
        if final && !isReduced && !skipping {
            slow = 0.35
            withAnimation(.easeOut(duration: 0.5)) {
                cameraSide = target
                cameraScale = 1.22
            }
        }

        // 4. 擊退、殘光、收招
        let knock = (guarded ? 6 : 14 + 16 * force) * direction
        withAnimation(.easeOut(duration: scaled(0.09))) {
            poses[target]?.offset = CGSize(width: knock, height: -knock * 0.45)
            poses[target]?.rotation = lethal ? 0 : 7 * direction * (0.4 + force)
            poses[target]?.scaleX = 0.96
            poses[target]?.scaleY = 1.04
            poses[target]?.white = 0
            poses[target]?.tint = 0.65
        }
        let last = hit == count || lethal
        if last {
            if !lethal {
                withAnimation(spring(0.45, bounce: 0.45).delay(scaled(0.1))) { settle(target) }
            }
            withAnimation(.easeOut(duration: scaled(0.45)).delay(scaled(0.1))) {
                poses[target]?.tint = 0
                dim = 0
            }
            withAnimation(spring(0.4, bounce: 0.3).delay(scaled(0.08))) { settle(attacker) }
            describe(multiplier: multiplier, weakness: weakness, critical: critical, guarded: guarded, count: hit, of: count)
            await wait(final ? 0.45 : lethal ? 0.3 : 0.62)
            if final { slow = 1 }
        } else {
            await wait(0.03)
        }
    }

    private func settle(_ side: BattleSide) {
        poses[side]?.offset = .zero
        poses[side]?.rotation = 0
        poses[side]?.scaleX = 1
        poses[side]?.scaleY = 1
    }

    private func describe(multiplier: Double, weakness: Bool, critical: Bool, guarded: Bool, count: Int, of total: Int) {
        var notes: [String] = []
        if total > 1 { notes.append(String(localized: "連續打中 \(count) 下！")) }
        if critical { notes.append(String(localized: "會心一擊！")) }
        if multiplier > 1 { notes.append(String(localized: "效果絕佳！")) }
        if multiplier < 1 { notes.append(String(localized: "效果不太好……")) }
        if weakness { notes.append(String(localized: "打中材質弱點！")) }
        if guarded { notes.append(String(localized: "被鐵壁擋下了大半！")) }
        if !notes.isEmpty { message = notes.joined(separator: " ") }
    }

    private func playImpactSound(kind: MoveKind, critical: Bool, strong: Bool, guarded: Bool, hit: Int, count: Int, final: Bool) {
        let sound = SoundFX.shared
        switch kind {
        case .elemental(let element): sound.play(.impact(element))
        case .ultimate(let element):
            sound.play(.impact(element))
            sound.play(.knockout, volume: 0.8)
        case .technique(.glassCeramic): sound.play(.shatter)
        case .technique where count > 1: sound.play(.combo(hit))
        default: sound.play(strong ? .superHit : .hit)
        }
        if guarded { sound.play(.guardUp, volume: 0.7) }
        if critical { sound.play(.critical, volume: 0.85) }
        if final { sound.play(.knockout) }
    }

    // MARK: 回復、自傷、倒下、上場

    private func heal(side: BattleSide, amount: Int, cause: HealCause, state newState: BattleSnapshot) async {
        withAnimation(spring(0.5)) { state = newState }
        let color = Theme.success
        switch cause {
        case .skill:
            add(.heal, at: side, duration: 1.1)
            SoundFX.shared.play(.heal)
            Haptics.soft()
            pushNumber(.init(side: side, text: "+\(amount)", style: .heal, color: color, shift: .zero))
            message = amount > 0
                ? String(localized: "\(name(side))回復了 \(amount) 點體力！")
                : String(localized: "\(name(side))的體力已經滿了。")
            await wait(0.85)
        case .drain, .leech, .holy:
            add(.flow(cause == .holy ? Element.light.color : color), at: side, duration: 0.7)
            await wait(0.35)
            SoundFX.shared.play(.heal, volume: 0.5)
            pushNumber(.init(side: side, text: "+\(amount)", style: .minor, color: color, shift: .zero))
            switch cause {
            case .drain: message = String(localized: "\(name(side))吸取了 \(amount) 點體力！")
            case .holy: message = String(localized: "聖光替\(name(side))回復了 \(amount) 點體力！")
            default: break
            }
            await wait(0.4)
        }
    }

    private func selfDamage(side: BattleSide, amount: Int, cause: SelfDamageCause, state newState: BattleSnapshot) async {
        withAnimation(.easeOut(duration: scaled(0.2))) { state = newState }
        let color: Color
        switch cause {
        case .burn:
            color = Element.fire.color
            add(.statusBurst(.burn), at: side, duration: 0.7)
            message = String(localized: "\(name(side))被灼傷，受到 \(amount) 點傷害！")
            SoundFX.shared.play(.cast(.fire), volume: 0.6)
        case .leech:
            color = Color(hex: 0x8BE06F)
            add(.statusBurst(.leech), at: side, duration: 0.7)
            message = String(localized: "寄生種子吸走了\(name(side)) \(amount) 點體力！")
            SoundFX.shared.play(.status, volume: 0.6)
        case .recoil:
            color = .white
            message = String(localized: "\(name(side))也受到了反作用力！")
            SoundFX.shared.play(.hit, volume: 0.6)
        case .reflect:
            color = Color(hex: 0xBFD8FF)
            add(.impact(nil, force: 0.3, critical: false, ultimate: false), at: side, duration: 0.5)
            message = String(localized: "鐵壁把傷害彈回給\(name(side))！")
            SoundFX.shared.play(.guardUp, volume: 0.6)
        }
        BattleHaptics.shared.play(.jab(0.4))
        poses[side]?.white = 0.7
        poses[side]?.tintColor = color
        poses[side]?.tint = 0.6
        withAnimation(.easeOut(duration: scaled(0.4))) {
            poses[side]?.white = 0
            poses[side]?.tint = 0
        }
        pushNumber(.init(side: side, text: "-\(amount)", style: .minor, color: color, shift: .zero))
        await wait(0.6)
        poses[side]?.tintColor = Color(hex: 0xFF5A5A)
    }

    private func fall(side: BattleSide, state newState: BattleSnapshot) async {
        state = newState
        message = String(localized: "\(name(side))倒下了！")
        SoundFX.shared.play(.faint)
        Haptics.warning()
        add(.defeat, at: side, duration: 1.0)
        withAnimation(.easeIn(duration: scaled(0.45))) { poses[side] = Self.fallenPose(side) }
        await wait(0.85)
    }

    private static func fallenPose(_ side: BattleSide) -> FighterPose {
        var pose = FighterPose()
        let direction = side == .player ? -1.0 : 1.0
        pose.offset = CGSize(width: 26 * direction, height: 46)
        pose.rotation = 28 * direction
        pose.scaleX = 0.8
        pose.scaleY = 0.8
        pose.tint = 0.4
        pose.tintColor = Color(hex: 0x1A2048)
        pose.opacity = 0
        return pose
    }

    private func enter(side: BattleSide, state newState: BattleSnapshot) async {
        var start = FighterPose()
        start.scaleX = 0.25
        start.scaleY = 0.25
        start.offset = CGSize(width: 0, height: 30)
        start.white = 1
        start.opacity = 0
        poses[side] = start
        state = newState
        if let fighter = fighter(side) {
            message = entryLine(side, fighter)
            add(.entry(fighter.element), at: side, duration: 0.9)
        }
        SoundFX.shared.play(.switchIn)
        Haptics.rigid()
        await wait(0.12)
        withAnimation(spring(0.5, bounce: 0.45)) { poses[side] = FighterPose() }
        await wait(0.7)
    }

    // MARK: 演出工具

    /// 往對手那邊的方向：我方往右上、對手往左下
    private func direction(_ side: BattleSide) -> Double { side == .player ? 1 : -1 }

    private func lungeOffset(_ side: BattleSide, reach: Double) -> CGSize {
        let from = layout.center(side), to = layout.center(side.other)
        return CGSize(width: (to.x - from.x) * reach, height: (to.y - from.y) * reach)
    }

    private func scaled(_ seconds: Double) -> Double { seconds / (speed * slow) }
    private func spring(_ duration: Double, bounce: Double = 0) -> Animation {
        .spring(duration: scaled(duration), bounce: bounce)
    }

    private func hitStop(_ seconds: Double) async {
        guard !isReduced, !skipping else { return }
        setFrozen(true)
        try? await Task.sleep(for: .seconds(seconds / max(1, speed * 0.7)))
        setFrozen(false)
    }

    private func setFrozen(_ value: Bool) {
        frozen = value
        applyRate()
    }

    /// 震動用「創傷值」累積：短時間連續挨打會越震越大，震幅是創傷的平方（小傷幾乎不動、重擊才狠）
    private func shake(force: Double) {
        guard !isReduced, !skipping else { return }
        let elapsed = Date.now.timeIntervalSince(traumaDate)
        trauma = min(1, max(0, trauma - elapsed * 2.6) + 0.28 + force * 0.6)
        traumaDate = .now
        shakeAmplitude = 26 * trauma * trauma
        shakeCount += 1
    }

    private func shock(at side: BattleSide, power: CGFloat) {
        guard !isReduced, !skipping else { return }
        shockSide = side
        shockPower = power
        shockCount += 1
    }

    private func screenFlash(_ color: Color, _ opacity: Double) {
        // 連續強閃光對光敏感的人不友善：減少動態效果時幾乎不閃
        flash = ScreenFlash(color: color, opacity: isReduced ? min(0.12, opacity) : opacity, count: flash.count + 1)
    }

    private func glitch(_ side: BattleSide, amount: Double) {
        guard !isReduced, !skipping else { return }
        poses[side]?.glitch = amount
        Task {
            try? await Task.sleep(for: .seconds(scaled(0.32)))
            poses[side]?.glitch = 0
        }
    }

    private func showNumber(target: BattleSide, damage: Int, multiplier: Double, weakness: Bool, critical: Bool, guarded: Bool) {
        let style: DamageNumber.Style = critical ? .critical : multiplier > 1 || weakness ? .strong : multiplier < 1 || guarded ? .weak : .normal
        let color: Color = switch style {
        case .critical: Color(hex: 0xFF8A3D)
        case .strong: Theme.goldLight
        case .weak: Color(hex: 0xB8C0DA)
        default: .white
        }
        pushNumber(.init(
            side: target, text: "\(damage)", caption: critical ? String(localized: "會心！") : nil, style: style, color: color,
            shift: CGSize(width: Double.random(in: -22...22), height: -Double(numberLane % 4) * 20)
        ))
        numberLane += 1
    }

    private func pushNumber(_ number: DamageNumber) {
        numbers.append(number)
        Task {
            try? await Task.sleep(for: .seconds(1.3))
            numbers.removeAll { $0.id == number.id }
        }
    }

    // MARK: 特效時鐘

    func stageTime(at date: Date) -> Double {
        clockBase + date.timeIntervalSince(clockDate) * clockRate
    }

    private func applyRate() {
        let now = Date.now
        clockBase = stageTime(at: now)
        clockDate = now
        clockRate = frozen ? 0 : speed * slow
    }

    private func add(_ kind: ActiveVFX.Kind, at side: BattleSide, duration: Double) {
        guard !skipping else { return }
        effects.append(ActiveVFX(kind: kind, side: side, start: stageTime(at: .now), duration: duration, seed: .random(in: 1...UInt64.max)))
        sweep()
    }

    /// 播完的特效馬上從畫面拿掉，沒有特效時畫布就停下來不重畫
    private func sweep() {
        guard !sweeping else { return }
        sweeping = true
        Task {
            while !effects.isEmpty {
                try? await Task.sleep(for: .milliseconds(120))
                let now = stageTime(at: .now)
                effects.removeAll { $0.start + $0.duration < now }
            }
            sweeping = false
        }
    }
}

// MARK: - 異常狀態的外觀與文字

extension StatusKind {
    var name: String {
        switch self {
        case .burn: String(localized: "灼傷")
        case .soaked: String(localized: "濕透")
        case .paralysis: String(localized: "麻痺")
        case .fear: String(localized: "恐懼")
        case .bind: String(localized: "纏繞")
        case .leech: String(localized: "寄生")
        }
    }

    var symbol: String {
        switch self {
        case .burn: "flame.fill"
        case .soaked: "drop.fill"
        case .paralysis: "bolt.fill"
        case .fear: "eye.trianglebadge.exclamationmark.fill"
        case .bind: "lasso"
        case .leech: "leaf.fill"
        }
    }

    var color: Color {
        switch self {
        case .burn: Element.fire.color
        case .soaked: Element.water.color
        case .paralysis: Element.thunder.color
        case .fear: Element.dark.color
        case .bind: Color(hex: 0xF3B6DC)
        case .leech: Color(hex: 0x8BE06F)
        }
    }

    func appliedLine(_ name: String) -> String {
        switch self {
        case .burn: String(localized: "\(name)被灼傷了，每回合都會扣血！")
        case .soaked: String(localized: "\(name)全身濕透，速度變慢了！")
        case .paralysis: String(localized: "\(name)麻痺了，可能會動不了！")
        case .fear: String(localized: "\(name)感到恐懼，攻擊下降了！")
        case .bind: String(localized: "\(name)被纏住，速度和防禦下降了！")
        case .leech: String(localized: "\(name)被種下了寄生種子！")
        }
    }
}
