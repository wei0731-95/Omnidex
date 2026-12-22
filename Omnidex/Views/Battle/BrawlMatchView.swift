import SwiftUI
import Pow
import ConfettiSwiftUI

/// 紅角、藍角的代表色
enum BrawlCorner {
    static let red = Color(hex: 0xFF7A6B)
    static let blue = Color(hex: 0x6FB8FF)

    static func color(_ side: BattleSide) -> Color { side == .player ? red : blue }
    static func label(_ side: BattleSide) -> String {
        side == .player ? String(localized: "紅角") : String(localized: "藍角")
    }
}

/// 一場內鬥的設定
struct BrawlMatchSetup: Identifiable {
    let id = UUID()
    var redID: String
    var blueID: String
    /// 押哪一邊（nil：沒押）
    var pick: BattleSide?
    /// 猜中可得的糖果
    var pickCandies = 0
    /// 開打前估的紅方勝率（用來判斷是不是爆冷門）
    var redWinRate: Double?
    /// 淘汰賽的輪次名稱；單挑是 nil
    var roundName: LocalizedStringResource?
}

/// 內鬥觀戰：雙方都由 AI 出招，可以加速或直接看結果
struct BrawlMatchView: View {
    let setup: BrawlMatchSetup
    /// 淘汰賽用：分出勝負時回報勝者 ID
    var onDecided: ((String) -> Void)?

    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @AppStorage("brawl.speed") private var speed = 1

    @State private var director = BattleDirector()
    @State private var turn = 0
    @State private var showIntro = true
    @State private var run = 0

    @State private var outcome: Outcome?
    @State private var confetti = 0

    struct Outcome {
        var winner: Combatant
        var loser: Combatant
        var winnerSide: BattleSide
        var turns: Int
        var reward: AppModel.BrawlResult?
    }

    private var isTournament: Bool { onDecided != nil }
    private var hasArena: Bool { UIImage(named: "bg_brawl") != nil }

    private var red: Combatant? { director.fighter(.player) }
    private var blue: Combatant? { director.fighter(.opponent) }

    var body: some View {
        ZStack {
            if hasArena {
                BattleBackdrop(director: director, imageName: "bg_brawl", zoom: 1.17, lift: 0.08)
            } else {
                BattleBackdrop(director: director, imageName: "bg_battle")
            }

            if director.state != nil {
                VStack(spacing: 0) {
                    topBar
                    BattleStage(director: director) { side, fighter in
                        cornerCard(fighter, side: side)
                    }
                    .padding(.top, hasArena ? 34 : 0)
                    .zIndex(1)
                    Spacer(minLength: 8)
                    BattleMessageBox(message: director.message, symbol: "megaphone.fill")
                    bottomPanel
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 10)
                .opacity(outcome == nil ? 1 : 0.12)
                .animation(.easeOut(duration: 0.4), value: outcome == nil)
            }

            BattleOverlay(director: director)
            if showIntro, let red, let blue { intro(red: red, blue: blue).transition(.opacity) }
            if let outcome { resultOverlay(outcome).transition(.opacity) }
        }
        .confettiCannon(trigger: $confetti, num: 70, colors: [Theme.gold, Theme.goldLight, BrawlCorner.red, BrawlCorner.blue], confettiSize: 10, rainHeight: 800, radius: 420)
        .preferredColorScheme(.dark)
        .task(id: run) { await play() }
        .onChange(of: speed, initial: true) { director.speed = Double(speed) }
    }

    // MARK: 開場

    private func intro(red: Combatant, blue: Combatant) -> some View {
        ZStack {
            Color.black.opacity(0.6).ignoresSafeArea()
            VStack(spacing: 22) {
                if let roundName = setup.roundName {
                    Text(roundName)
                        .font(.system(size: 14, weight: .heavy, design: .rounded))
                        .tracking(3)
                        .foregroundStyle(Theme.goldGradient)
                }
                HStack(spacing: 10) {
                    introCorner(red, side: .player)
                        .transition(.move(edge: .leading))
                    Text(verbatim: "VS")
                        .font(.system(size: 44, weight: .black, design: .rounded).italic())
                        .foregroundStyle(Theme.goldGradient)
                        .shadow(color: Theme.gold, radius: 14)
                    introCorner(blue, side: .opponent)
                        .transition(.move(edge: .trailing))
                }
                if let pick = setup.pick {
                    pickChip(pick)
                }
            }
            .padding(.horizontal, 16)
            .transition(.movingParts.pop(Theme.gold))
        }
    }

    private func introCorner(_ combatant: Combatant, side: BattleSide) -> some View {
        VStack(spacing: 8) {
            Text(BrawlCorner.label(side))
                .font(AppFont.title(13))
                .foregroundStyle(BrawlCorner.color(side))
            MonsterArtView(combatant: combatant)
                .scaleEffect(x: side == .player ? -1 : 1)
                .frame(width: 120, height: 120)
                .background(Circle().fill(BrawlCorner.color(side).opacity(0.18)).blur(radius: 14))
            Text(combatant.name)
                .font(AppFont.title(16))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(verbatim: "Lv \(combatant.level)")
                .font(AppFont.number(12, weight: .semibold))
                .foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity)
    }

    private func pickChip(_ pick: BattleSide) -> some View {
        let name = (pick == .player ? red : blue)?.name ?? ""
        return HStack(spacing: 6) {
            Image(systemName: "hand.point.right.fill")
                .foregroundStyle(BrawlCorner.color(pick))
            Text("你押了\(name)")
                .font(AppFont.title(14))
                .foregroundStyle(Theme.textPrimary)
            if setup.pickCandies > 0 {
                CandyCount(count: setup.pickCandies, size: 13)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Capsule().fill(Theme.surface.opacity(0.9)))
        .overlay(Capsule().strokeBorder(BrawlCorner.color(pick).opacity(0.6), lineWidth: 1))
    }

    // MARK: 上方

    private var topBar: some View {
        HStack {
            CircleIconButton(systemName: "xmark", size: 40) { dismiss() }
                .accessibilityLabel(Text("離開"))
                .disabled(outcome != nil)
            Spacer()
            VStack(spacing: 1) {
                Group {
                    if let roundName = setup.roundName {
                        Text(roundName)
                    } else {
                        Text("背包內鬥")
                    }
                }
                .font(AppFont.title(15))
                .foregroundStyle(Theme.textPrimary)
                Text("第 \(max(1, turn)) 回合")
                    .font(AppFont.ui(11))
                    .foregroundStyle(Theme.textSecondary)
                    .contentTransition(.numericText())
            }
            Spacer()
            SpeedButton(speed: $speed)
        }
        .padding(.top, 6)
    }

    // MARK: 戰場

    private func cornerCard(_ combatant: Combatant, side: BattleSide) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Circle().fill(BrawlCorner.color(side)).frame(width: 7, height: 7)
                Text(BrawlCorner.label(side))
                    .font(AppFont.title(11))
                    .foregroundStyle(BrawlCorner.color(side))
                if setup.pick == side {
                    Text("你押的")
                        .font(.system(size: 9, weight: .heavy, design: .rounded))
                        .foregroundStyle(Theme.ink)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(Theme.goldGradient))
                }
            }
            .padding(.leading, 4)
            HPCard(combatant: combatant, isPlayer: true)
        }
    }

    private var bottomPanel: some View {
        VStack(spacing: 10) {
            if let pick = setup.pick {
                pickChip(pick)
            }
            Button {
                Haptics.tap()
                director.skip()
            } label: {
                Label("直接看結果", systemImage: "forward.end.fill")
            }
            .buttonStyle(GhostButtonStyle(height: 50))
            .disabled(director.skipping || showIntro || outcome != nil)
            .opacity(director.skipping ? 0.5 : 1)
        }
        .frame(minHeight: 120, alignment: .bottom)
    }

    // MARK: 流程

    private func play() async {
        guard let redMonster = app.monster(id: setup.redID), let blueMonster = app.monster(id: setup.blueID) else {
            dismiss()
            return
        }
        var current = BattleEngine(player: [redMonster.combatant()], opponent: [blueMonster.combatant()], seed: .random(in: 1...UInt64.max))
        outcome = nil
        showIntro = true
        turn = 0
        // 解說用的名字前面加上紅角／藍角（同名的物靈對打也分得出是誰）
        director.displayName = { side, fighter in
            side == .player ? String(localized: "紅角\(fighter.name)") : String(localized: "藍角\(fighter.name)")
        }
        director.reset(to: current.snapshot)
        director.message = String(localized: "紅角\(current.activePlayer.name)對上藍角\(current.activeOpponent.name)！")
        SoundFX.shared.play(.reveal)
        Haptics.heavy()
        try? await Task.sleep(for: .seconds(1.6))
        guard !Task.isCancelled else { return }
        withAnimation(.easeOut(duration: 0.4)) { showIntro = false }
        await director.wait(0.5)
        director.message = String(localized: "比賽開始！")
        await director.wait(0.6)

        while current.winner == nil && current.turn < Brawl.maxTurns {
            if Task.isCancelled { return }
            if director.skipping {
                current.autoPlay(maxTurns: Brawl.maxTurns)
                withAnimation { turn = current.turn }
                director.jump(to: current.snapshot)
                break
            }
            let steps = current.playAutoTurn()
            withAnimation { turn = current.turn }
            await director.play(steps)
            director.sync(to: current.snapshot)
            await director.wait(0.2)
        }
        guard !Task.isCancelled else { return }
        await finish(current)
    }

    private func finish(_ final: BattleEngine) async {
        let side = Brawl.decide(final)
        let winner = final.active(side)
        let loser = final.active(side.other)
        // 直接看結果、或打到回合上限時，輸的那隻還站著，補一個倒下
        director.knockDown(side.other)
        director.message = String(localized: "\(director.name(side))獲勝！")
        SoundFX.shared.play(.victory)
        Haptics.success()
        try? await Task.sleep(for: .seconds(0.7))
        guard !Task.isCancelled else { return }

        var reward: AppModel.BrawlResult?
        if let w = app.monster(id: winner.id), let l = app.monster(id: loser.id) {
            reward = app.recordBrawl(
                winner: w, loser: l,
                pickedWinner: setup.pick.map { $0 == side },
                pickCandies: setup.pickCandies
            )
        }
        onDecided?(winner.id)
        withAnimation(.spring(duration: 0.5)) {
            outcome = Outcome(winner: winner, loser: loser, winnerSide: side, turns: final.turn, reward: reward)
        }
        if reward?.pickCorrect == true || isTournament { confetti += 1 }
    }

    // MARK: 結算

    private func resultOverlay(_ outcome: Outcome) -> some View {
        let tint = BrawlCorner.color(outcome.winnerSide)
        return ZStack {
            Color.black.opacity(0.62).ignoresSafeArea()
                .overlay {
                    LightRays(color: tint.mix(with: Theme.goldLight, by: 0.5))
                        .frame(width: 900, height: 900)
                        .opacity(0.45)
                        .offset(y: -240)
                        .allowsHitTesting(false)
                }
            ScrollView {
                VStack(spacing: 16) {
                    VStack(spacing: 6) {
                        if let roundName = setup.roundName {
                            Text(roundName)
                                .font(.system(size: 13, weight: .heavy, design: .rounded))
                                .tracking(3)
                                .foregroundStyle(Theme.goldGradient)
                        }
                        Text("\(BrawlCorner.label(outcome.winnerSide))勝出")
                            .font(AppFont.title(15))
                            .foregroundStyle(tint)
                    }
                    .padding(.top, 50)

                    ZStack(alignment: .top) {
                        MonsterArtView(combatant: outcome.winner, floating: true)
                            .frame(width: 170, height: 170)
                            .background(Circle().fill(tint.opacity(0.22)).blur(radius: 24))
                        Image(systemName: "crown.fill")
                            .font(.system(size: 30))
                            .foregroundStyle(Theme.goldGradient)
                            .shadow(color: Theme.gold, radius: 10)
                            .offset(y: -22)
                    }
                    .padding(.top, 22)
                    .transition(.movingParts.pop(Theme.gold))

                    Text("\(outcome.winner.name)獲勝！")
                        .font(AppFont.display(36))
                        .foregroundStyle(Theme.goldGradient)
                        .shadow(color: Theme.gold.opacity(0.6), radius: 14)
                        .multilineTextAlignment(.center)
                        .minimumScaleFactor(0.6)
                        .lineLimit(2)
                    Text(flavor(outcome))
                        .font(AppFont.story(15))
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.center)

                    if setup.pick != nil, let reward = outcome.reward {
                        pickCard(outcome, reward: reward)
                    }
                    if let reward = outcome.reward {
                        expCard(outcome, reward: reward)
                    }

                    HStack(spacing: 12) {
                        if isTournament {
                            Button("回到賽程") { dismiss() }
                                .buttonStyle(GoldButtonStyle())
                        } else {
                            Button("再比一場") {
                                withAnimation(.easeOut(duration: 0.3)) { self.outcome = nil }
                                run += 1
                            }
                            .buttonStyle(GhostButtonStyle())
                            Button("離開") { dismiss() }
                                .buttonStyle(GoldButtonStyle())
                        }
                    }
                    .padding(.top, 4)
                }
                .padding(.horizontal, 22)
                .padding(.bottom, 30)
            }
            .scrollIndicators(.hidden)
        }
    }

    private func flavor(_ outcome: Outcome) -> String {
        let left = Int((outcome.winner.hpFraction * 100).rounded())
        let line: String
        if let rate = setup.redWinRate {
            let winnerRate = outcome.winnerSide == .player ? rate : 1 - rate
            if Brawl.odds(forWinRate: winnerRate) == .underdog {
                line = String(localized: "爆冷門！誰都沒想到會是牠。")
            } else {
                line = Self.marginLine(hpLeft: outcome.winner.hpFraction)
            }
        } else {
            line = Self.marginLine(hpLeft: outcome.winner.hpFraction)
        }
        return String(localized: "\(line)\n剩下 \(left)% 體力，打了 \(outcome.turns) 回合")
    }

    private static func marginLine(hpLeft: Double) -> String {
        if hpLeft >= 0.7 { return String(localized: "壓倒性的勝利！") }
        if hpLeft >= 0.3 { return String(localized: "漂亮的一戰！") }
        return String(localized: "千鈞一髮的險勝！")
    }

    private func pickCard(_ outcome: Outcome, reward: AppModel.BrawlResult) -> some View {
        HStack(spacing: 12) {
            Image(systemName: reward.pickCorrect == true ? "checkmark.seal.fill" : "xmark.seal.fill")
                .font(.system(size: 26))
                .foregroundStyle(reward.pickCorrect == true ? Theme.success : Theme.textTertiary)
            VStack(alignment: .leading, spacing: 3) {
                Text(reward.pickCorrect == true ? "猜中了！" : "沒猜中……")
                    .font(AppFont.title(17))
                    .foregroundStyle(Theme.textPrimary)
                Group {
                    if reward.pickCorrect != true {
                        Text("下次再試試你的眼光。")
                    } else if reward.candies > 0 {
                        Text("押中的獎勵已經放進背包。")
                    } else if reward.candyCapped {
                        Text("今天的內鬥糖果已經拿滿，明天再來。")
                    } else {
                        Text("押熱門沒有糖果，下次押冷門試試！")
                    }
                }
                .font(AppFont.ui(13))
                .foregroundStyle(Theme.textSecondary)
            }
            Spacer(minLength: 0)
            if reward.candies > 0 {
                CandyCount(count: reward.candies, size: 18)
                    .transition(.movingParts.pop(Color(hex: 0xFFB3DA)))
            }
        }
        .padding(16)
        .glassCard(border: reward.pickCorrect == true ? [Theme.success.opacity(0.7), Theme.border.opacity(0.4), Theme.success.opacity(0.3)] : nil)
    }

    private func expCard(_ outcome: Outcome, reward: AppModel.BrawlResult) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if reward.winnerExp > 0 {
                expRow(outcome.winner.name, exp: reward.winnerExp, icon: "crown.fill")
                expRow(outcome.loser.name, exp: reward.loserExp, icon: "figure.fall")
                ForEach(reward.levelUps, id: \.name) { item in
                    HStack {
                        Image(systemName: "arrow.up.circle.fill").foregroundStyle(Theme.success)
                        Text("\(item.name) 升到 Lv \(item.level)！")
                            .font(AppFont.title(15))
                            .foregroundStyle(Theme.success)
                        Spacer()
                    }
                }
                Text("今天還有 \(reward.rewardedLeft) 場內鬥有經驗")
                    .font(AppFont.ui(12))
                    .foregroundStyle(Theme.textTertiary)
            } else {
                Label {
                    Text("今天的 \(Brawl.dailyRewardedMatches) 場內鬥經驗已經用完，明天再來！還是可以繼續打著玩。")
                } icon: {
                    Image(systemName: "moon.zzz.fill").foregroundStyle(Theme.gold)
                }
                .font(AppFont.ui(14))
                .foregroundStyle(Theme.textSecondary)
            }
            let record = app.brawlRecord(for: outcome.winner.id)
            Divider().overlay(Theme.border)
            Text("\(outcome.winner.name) 內鬥戰績 \(record.wins) 勝 \(record.losses) 敗")
                .font(AppFont.ui(13))
                .foregroundStyle(Theme.textSecondary)
        }
        .padding(16)
        .glassCard()
    }

    private func expRow(_ name: String, exp: Int, icon: String) -> some View {
        HStack {
            Image(systemName: icon).foregroundStyle(Theme.gold).frame(width: 22)
            Text(name).font(AppFont.ui(15)).foregroundStyle(Theme.textSecondary).lineLimit(1)
            Spacer()
            Text(verbatim: "+\(exp) EXP").font(AppFont.number(16)).foregroundStyle(Theme.goldGradient)
        }
    }
}
