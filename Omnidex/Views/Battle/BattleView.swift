import SwiftUI
import Pow
import ConfettiSwiftUI

/// 回合制對戰：每回合玩家選一個行動，對手由 AI 決定。演出全部交給 `BattleDirector`。
struct BattleView: View {
    let setup: BattleSetup
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    @AppStorage("battle.speed") private var speed = 1
    @AppStorage("battle.auto") private var isAuto = false

    @State private var engine: BattleEngine?
    @State private var director = BattleDirector()
    @State private var myIDs: [String] = []
    @State private var isBusy = true
    @State private var showIntro = true
    @State private var turnTask: Task<Void, Never>?

    // 戰報素材
    @State private var highlights: [String] = []
    @State private var finisher: String?

    // 結算
    @State private var result: ResultState?
    @State private var confetti = 0
    @State private var confirmQuit = false

    struct ResultState {
        var didWin: Bool
        var myKOs: Int
        var theirKOs: Int
        var report: String?
        var outcome: AppModel.BattleOutcome?
        var levelUps: [(name: String, level: Int)] = []
        var towerReward: Tower.Reward?
    }

    var body: some View {
        ZStack {
            if setup.towerFloor != nil, UIImage(named: "bg_tower_arena") != nil {
                BattleBackdrop(director: director, imageName: "bg_tower_arena", zoom: 1.16, lift: 0.07)
            } else {
                BattleBackdrop(director: director, imageName: "bg_battle")
            }

            if let engine {
                VStack(spacing: 0) {
                    topBar(turn: engine.turn)
                    BattleStage(director: director) { side, fighter in
                        HPCard(combatant: fighter, isPlayer: side == .player)
                    }
                    .zIndex(1)   // 特效要能蓋過下面的面板
                    Spacer(minLength: 4)
                    BattleMessageBox(message: director.message)
                    if let state = director.state {
                        BattleCommandPanel(
                            team: state.player, activeIndex: state.playerIndex, foe: state.active(.opponent),
                            actions: isBusy ? [] : engine.legalActions(for: .player),
                            isEnabled: !isBusy && !isAuto && result == nil
                        ) { action in
                            Haptics.tap()
                            takeTurn(action)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 10)
                // 結算時把戰場的血條、按鈕淡掉，才不會從半透明的結算畫面後面透出來
                .opacity(result == nil ? 1 : 0.12)
                .animation(.easeOut(duration: 0.4), value: result == nil)
            }

            BattleOverlay(director: director)
            if showIntro, let engine { intro(engine).transition(.opacity) }
            if let result { resultOverlay(result).transition(.opacity) }
        }
        .confettiCannon(trigger: $confetti, num: 80, colors: [Theme.gold, Theme.goldLight, .white, Element.fire.color], confettiSize: 10, rainHeight: 800, radius: 420)
        .preferredColorScheme(.dark)
        .task { await start() }
        .onChange(of: speed, initial: true) { director.speed = Double(speed) }
        .onChange(of: isAuto) { if isAuto && !isBusy { takeTurn(nil) } }
        // 中途放棄才停；已經結算的話讓戰報在背景寫完
        .onDisappear { if result == nil { turnTask?.cancel() } }
        .confirmationDialog("要放棄這場對戰嗎？", isPresented: $confirmQuit, titleVisibility: .visible) {
            Button("放棄並離開", role: .destructive) { dismiss() }
            Button("繼續戰鬥", role: .cancel) {}
        } message: {
            Text("放棄不會留下紀錄。")
        }
    }

    // MARK: 開場

    private func intro(_ engine: BattleEngine) -> some View {
        let avatar = setup.kind == .doctor
            ? AnyView(DoctorAvatar(size: 74))
            : AnyView(InitialAvatar(text: setup.initial, color: setup.color, size: 74, imageName: setup.avatarImage))
        return VersusIntro(
            foe: VersusSide(name: setup.opponentName, subtitle: setup.opponentTitle, color: setup.color, avatar: avatar, team: engine.opponent),
            me: VersusSide(name: app.trainer.name, subtitle: nil, color: Theme.gold,
                           avatar: AnyView(InitialAvatar(text: app.trainer.name, color: Theme.gold, size: 74, imageName: InitialAvatar.trainerImage(for: app.cloud.uid))), team: engine.player)
        )
    }

    // MARK: 上方

    private func topBar(turn: Int) -> some View {
        HStack(spacing: 8) {
            Button {
                confirmQuit = true
            } label: {
                Image(systemName: "flag.fill")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(.black.opacity(0.4)))
                    .overlay(Circle().strokeBorder(.white.opacity(0.2)))
            }
            .buttonStyle(PressableStyle(scale: 0.9))
            .disabled(result != nil)
            .accessibilityLabel(Text("放棄對戰"))
            Color.clear.frame(width: 40, height: 1)
            Spacer(minLength: 0)
            VStack(spacing: 3) {
                HStack(spacing: 8) {
                    teamDots(director.state?.player ?? [], tint: Theme.gold)
                    Text(verbatim: "VS").font(.system(size: 13, weight: .black, design: .rounded)).foregroundStyle(Theme.textSecondary)
                    teamDots(director.state?.opponent ?? [], tint: setup.color)
                }
                Text("第 \(max(1, turn)) 回合")
                    .font(AppFont.ui(12))
                    .foregroundStyle(Theme.textSecondary)
                    .contentTransition(.numericText())
            }
            Spacer(minLength: 0)
            AutoButton(isOn: $isAuto)
            SpeedButton(speed: $speed)
        }
        .padding(.top, 6)
    }

    private func teamDots(_ team: [Combatant], tint: Color) -> some View {
        HStack(spacing: 4) {
            ForEach(team, id: \.id) { member in
                Circle()
                    .fill(member.isFainted ? Color.white.opacity(0.15) : tint)
                    .frame(width: 10, height: 10)
                    .overlay(Circle().strokeBorder(.white.opacity(0.3), lineWidth: 0.5))
            }
        }
    }

    // MARK: 流程

    private func start() async {
        guard engine == nil else { return }
        let team = app.defenseTeam
        guard !team.isEmpty, !setup.team.isEmpty else { dismiss(); return }
        myIDs = team.map(\.monsterID)
        // 自動戰鬥時我方也用最聰明的 AI，不會替玩家亂打
        let new = BattleEngine(
            player: team.map { $0.combatant() }, opponent: setup.team.map { $0.combatant() },
            seed: UInt64.random(in: 1...UInt64.max), playerAI: .hard, opponentAI: setup.aiLevel
        )
        let opponentName = setup.opponentName
        director.displayName = { side, fighter in
            side == .player ? fighter.name : String(localized: "對手的\(fighter.name)")
        }
        director.entryLine = { side, fighter in
            side == .player ? String(localized: "上吧，\(fighter.name)！") : String(localized: "\(opponentName)派出了\(fighter.name)！")
        }
        director.reset(to: new.snapshot)
        director.message = String(localized: "\(setup.opponentName)向你發起了挑戰！")
        engine = new
        SoundFX.shared.play(.reveal)
        Haptics.heavy()
        try? await Task.sleep(for: .seconds(0.4))
        BattleHaptics.shared.play(.heavy)
        try? await Task.sleep(for: .seconds(1.5))
        guard !Task.isCancelled else { return }
        withAnimation(.easeOut(duration: 0.35)) { showIntro = false }
        try? await Task.sleep(for: .seconds(0.45))
        guard !Task.isCancelled else { return }
        isBusy = false
        director.message = String(localized: "要使用哪一招？長按可以看說明。")
        if isAuto { takeTurn(nil) }
    }

    /// 打一回合。`action` 是 nil 就由 AI 代打（自動戰鬥）。
    private func takeTurn(_ action: BattleAction?) {
        guard var current = engine, !isBusy, result == nil else { return }
        isBusy = true
        let steps = if let action { current.playTurn(action) } else { current.playAutoTurn() }
        engine = current
        collectHighlights(steps)
        turnTask = Task {
            await director.play(steps)
            guard !Task.isCancelled else { return }
            director.sync(to: current.snapshot)
            if let winner = current.winner {
                await finish(winner: winner, engine: current)
                return
            }
            if isAuto { try? await Task.sleep(for: .seconds(0.3 / Double(speed))) }
            guard !Task.isCancelled else { return }
            isBusy = false
            director.message = String(localized: "要使用哪一招？")
            if isAuto { takeTurn(nil) }
        }
    }

    /// 把這回合的精彩片段記下來給戰報用（必殺、會心、效果絕佳、最後一擊）
    private func collectHighlights(_ steps: [BattleStep]) {
        var move: (side: BattleSide, name: String, isUltimate: Bool)?
        for step in steps {
            let mine = step.state.active(.player).name, foe = step.state.active(.opponent).name
            switch step.event {
            case .move(let side, let info):
                move = (side, info.name, info.skillIndex == nil)
            case .hit(let target, _, let multiplier, _, let critical, _, _, _):
                guard target == .opponent, let move, move.side == .player else { continue }
                if move.isUltimate {
                    highlights.insert(String(localized: "\(mine)放出必殺技「\(move.name)」轟向\(foe)"), at: 0)
                } else if critical {
                    highlights.append(String(localized: "\(mine)的「\(move.name)」打出會心一擊，重創了\(foe)"))
                } else if multiplier > 1 {
                    highlights.append(String(localized: "\(mine)的「\(move.name)」打出效果絕佳，重創了\(foe)"))
                }
            case .faint(let side):
                if side == .opponent, let move, move.side == .player {
                    finisher = String(localized: "\(mine)的「\(move.name)」")
                }
            default:
                break
            }
        }
    }

    private func finish(winner: BattleSide, engine: BattleEngine) async {
        let didWin = winner == .player
        if didWin, engine.player.filter({ !$0.isFainted }).count == 1, engine.activePlayer.hpFraction < 0.25 {
            highlights.insert(String(localized: "\(engine.activePlayer.name)在只剩一口氣時完成逆轉"), at: 0)
        }
        director.message = didWin ? String(localized: "你贏了！") : String(localized: "你輸了……")
        SoundFX.shared.play(didWin ? .victory : .defeat)
        if didWin { Haptics.success() } else { Haptics.error() }
        try? await Task.sleep(for: .seconds(0.6))
        withAnimation(.spring(duration: 0.5)) {
            result = ResultState(didWin: didWin, myKOs: engine.playerKOs, theirKOs: engine.opponentKOs)
        }
        if didWin { confetti += 1 }

        let summary = BattleSummary(
            trainerName: app.trainer.name, opponentName: setup.opponentName, didWin: didWin,
            myKOs: engine.playerKOs, theirKOs: engine.opponentKOs,
            myTeam: engine.player.map(\.name), theirTeam: engine.opponent.map(\.name),
            highlights: highlights, finisher: finisher
        )
        // 先結算（經驗、升級、挑戰塔獎勵馬上顯示，「離開」也不用等戰報），戰報寫好再補上
        let mine = myIDs.compactMap { app.monster(id: $0) }
        let levelsBefore = Dictionary(uniqueKeysWithValues: mine.map { ($0.monsterID, $0.level) })
        let outcome = app.recordBattle(
            opponentName: setup.opponentName, opponentKind: setup.kind, opponentUID: setup.uid,
            engine: engine, myMonsters: mine, narrative: BattleNarrator.fallback(summary)
        )
        let levelUps = mine.compactMap { m -> (String, Int)? in
            guard let before = levelsBefore[m.monsterID], m.level > before else { return nil }
            return (m.name, m.level)
        }
        if !levelUps.isEmpty { SoundFX.shared.play(.levelUp) }
        let towerReward = didWin ? setup.towerFloor.flatMap { app.clearTowerFloor($0) } : nil
        withAnimation(.spring(duration: 0.5)) {
            result?.outcome = outcome
            result?.towerReward = towerReward
            result?.levelUps = levelUps.map { (name: $0.0, level: $0.1) }
        }

        let report = await BattleNarrator.report(for: summary)
        if let log = outcome?.log { app.publishBattleReport(report, for: log) }
        // 玩家已經按了「再戰一次」就不要把舊戰報塞進新的一場
        guard self.engine?.seed == engine.seed else { return }
        withAnimation(.spring(duration: 0.5)) { result?.report = report }
    }

    private func rematch() {
        withAnimation(.easeOut(duration: 0.3)) { result = nil }
        engine = nil
        highlights = []
        finisher = nil
        isBusy = true
        showIntro = true
        Task { await start() }
    }

    // MARK: 結算

    private func resultOverlay(_ result: ResultState) -> some View {
        ZStack {
            Color.black.opacity(0.6).ignoresSafeArea()
                // 光芒放在 overlay，不參與排版（否則整個結算畫面會被撐到 900 寬）
                .overlay {
                    if result.didWin {
                        LightRays(color: Theme.goldLight)
                            .frame(width: 900, height: 900)
                            .opacity(0.55)
                            .offset(y: -220)
                            .allowsHitTesting(false)
                    }
                }
            ScrollView {
                VStack(spacing: 18) {
                    Text(result.didWin ? "勝利！" : "落敗……")
                        .font(AppFont.display(54))
                        .foregroundStyle(result.didWin ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(Theme.textSecondary))
                        .shadow(color: result.didWin ? Theme.gold.opacity(0.8) : .clear, radius: 18)
                        .transition(.movingParts.pop(Theme.gold))
                        .padding(.top, 60)
                    Text(verbatim: "\(result.myKOs) : \(result.theirKOs)")
                        .font(AppFont.number(30))
                        .foregroundStyle(Theme.textPrimary)

                    if let outcome = result.outcome {
                        VStack(spacing: 8) {
                            expRow(icon: "person.fill", title: String(localized: "訓練家"), value: "+\(outcome.trainerExp) EXP")
                            expRow(icon: "pawprint.fill", title: String(localized: "出戰物靈"), value: String(localized: "各 +\(outcome.monsterExp) EXP"))
                            if let tower = result.towerReward {
                                HStack {
                                    Image(systemName: "building.columns.fill").foregroundStyle(Element.dark.color).frame(width: 22)
                                    Text("挑戰塔首次通過").font(AppFont.ui(15)).foregroundStyle(Theme.textSecondary)
                                    Spacer()
                                    Text(verbatim: "+\(tower.exp) EXP").font(AppFont.number(16)).foregroundStyle(Theme.goldGradient)
                                    if tower.candies > 0 { CandyCount(count: tower.candies, size: 15) }
                                }
                                .transition(.movingParts.pop(Element.dark.color))
                            }
                            ForEach(result.levelUps, id: \.name) { item in
                                HStack {
                                    Image(systemName: "arrow.up.circle.fill").foregroundStyle(Theme.success)
                                    Text("\(item.name) 升到 Lv \(item.level)！")
                                        .font(AppFont.title(15))
                                        .foregroundStyle(Theme.success)
                                    Spacer()
                                }
                                .transition(.movingParts.pop(Theme.success))
                            }
                        }
                        .padding(16)
                        .glassCard()
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                    }

                    if let report = result.report {
                        DoctorBubble(text: report)
                            .transition(.opacity)
                    } else {
                        HStack(spacing: 10) {
                            DoctorAvatar(size: 36)
                            Text("博士正在寫戰報").font(AppFont.story(15)).foregroundStyle(Theme.textSecondary)
                            TypingDots()
                            Spacer()
                        }
                        .padding(14)
                        .glassCard(cornerRadius: 18)
                    }

                    if result.outcome != nil {
                        HStack(spacing: 12) {
                            // 挑戰塔贏了就往上一層，不用再打同一層
                            if setup.kind != .friend && !(setup.towerFloor != nil && result.didWin) {
                                Button("再戰一次") { rematch() }
                                    .buttonStyle(GhostButtonStyle())
                            }
                            Button("離開") { dismiss() }
                                .buttonStyle(GoldButtonStyle())
                        }
                        .transition(.opacity)
                    }
                }
                .padding(.horizontal, 22)
                .padding(.bottom, 30)
            }
            .scrollIndicators(.hidden)
        }
    }

    private func expRow(icon: String, title: String, value: String) -> some View {
        HStack {
            Image(systemName: icon).foregroundStyle(Theme.gold).frame(width: 22)
            Text(title).font(AppFont.ui(15)).foregroundStyle(Theme.textSecondary)
            Spacer()
            Text(value).font(AppFont.number(16)).foregroundStyle(Theme.goldGradient)
        }
    }
}
