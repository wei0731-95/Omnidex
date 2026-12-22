import SwiftUI
import SwiftData
import Pow
import ConfettiSwiftUI

/// 背包盃淘汰賽的賽程表：押冠軍、一場一場看或快轉、冠軍頒獎
struct BrawlCupBoardView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Query private var monsters: [Monster]

    @State private var bracket: BrawlBracket
    @State private var championPick: String?
    @State private var watching: BrawlMatchSetup?
    @State private var watchingMatch: BrawlBracket.Match?
    @State private var simulating = false
    @State private var ticker: String?
    @State private var championResult: AppModel.BrawlChampionResult?
    @State private var showChampion = false
    @State private var confetti = 0
    @State private var confirmQuit = false

    private static let cardHeight: CGFloat = 78
    private static let cardWidth: CGFloat = 150

    init(entrants: [String]) {
        _bracket = State(initialValue: BrawlBracket(entrants: entrants))
    }

    var body: some View {
        ZStack {
            SceneBackdrop(imageName: UIImage(named: "bg_brawl") != nil ? "bg_brawl" : "bg_battle", dim: 0.45)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                header
                pickHint
                    .padding(.horizontal, 20)
                    .padding(.bottom, 8)
                bracketBoard
                Spacer(minLength: 0)
                controls
                    .padding(.horizontal, 20)
                    .padding(.bottom, 12)
            }
            // 頒獎台是半透明的，底下的賽程和按鈕淡掉才不會透出來
            .opacity(showChampion ? 0.1 : 1)
            .animation(.easeOut(duration: 0.4), value: showChampion)

            if showChampion, let championID = bracket.champion, let champion = monster(championID) {
                championOverlay(champion)
                    .transition(.opacity)
            }
        }
        .confettiCannon(trigger: $confetti, num: 90, colors: [Theme.gold, Theme.goldLight, .white, BrawlCorner.red, BrawlCorner.blue], confettiSize: 11, rainHeight: 900, radius: 460)
        .preferredColorScheme(.dark)
        .fullScreenCover(item: $watching, onDismiss: revealChampionIfNeeded) { setup in
            BrawlMatchView(setup: setup) { winner in
                if let match = watchingMatch { decide(match, winner: winner) }
            }
        }
        .confirmationDialog("要放棄這場淘汰賽嗎？", isPresented: $confirmQuit, titleVisibility: .visible) {
            Button("放棄並離開", role: .destructive) { dismiss() }
            Button("繼續比賽", role: .cancel) {}
        } message: {
            Text("已經打完的場次，經驗值會保留。")
        }
    }

    private func monster(_ id: String?) -> Monster? {
        guard let id else { return nil }
        return monsters.first { $0.monsterID == id }
    }

    // MARK: 上方

    private var header: some View {
        HStack(alignment: .center) {
            CircleIconButton(systemName: "xmark", size: 40) {
                if bracket.hasStarted && !bracket.isFinished { confirmQuit = true } else { dismiss() }
            }
            .accessibilityLabel(Text("關閉"))
            Spacer()
            VStack(spacing: 0) {
                Text(verbatim: "BACKPACK CUP")
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .tracking(3)
                    .foregroundStyle(Theme.goldGradient)
                Text("背包盃")
                    .font(AppFont.display(26))
                    .foregroundStyle(Theme.textPrimary)
            }
            Spacer()
            Text(verbatim: "\(bracket.playedCount)/\(bracket.totalMatches)")
                .font(AppFont.number(16))
                .foregroundStyle(Theme.goldGradient)
                .contentTransition(.numericText())
                .frame(width: 40)
                .accessibilityLabel(Text("已打 \(bracket.playedCount) 場，共 \(bracket.totalMatches) 場"))
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 10)
    }

    private var pickHint: some View {
        HStack(spacing: 10) {
            Image(systemName: championPick == nil ? "hand.tap.fill" : "hand.point.right.fill")
                .foregroundStyle(Theme.gold)
            Group {
                if let pick = monster(championPick) {
                    Text("你押\(pick.name)拿冠軍")
                } else if bracket.hasStarted {
                    Text("這場沒有押冠軍")
                } else {
                    Text("開打前點一隻押冠軍，押中有糖果")
                }
            }
            .font(AppFont.ui(13))
            .foregroundStyle(Theme.textPrimary)
            Spacer(minLength: 4)
            if championPick != nil || !bracket.hasStarted {
                CandyCount(count: Brawl.championCandies(entrants: bracket.entrants.count), size: 13)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .glassCard(cornerRadius: 14)
    }

    // MARK: 賽程表

    private var bracketBoard: some View {
        let firstRound = bracket.rounds.first?.count ?? 1
        let columnHeight = CGFloat(firstRound) * (Self.cardHeight + 18)
        return ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(bracket.rounds.indices, id: \.self) { round in
                        VStack(spacing: 8) {
                            Text(bracket.roundName(round))
                                .font(AppFont.title(13))
                                .foregroundStyle(round == bracket.nextMatch?.round ? Theme.gold : Theme.textSecondary)
                            VStack(spacing: 0) {
                                ForEach(bracket.rounds[round]) { match in
                                    Spacer(minLength: 0)
                                    matchCard(match)
                                    Spacer(minLength: 0)
                                }
                            }
                            .frame(height: columnHeight)
                        }
                        .id(round)
                    }
                    championColumn(height: columnHeight)
                        .id(bracket.rounds.count)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 6)
            }
            .scrollIndicators(.hidden)
            .onChange(of: bracket.nextMatch?.round) { _, round in
                withAnimation(.smooth(duration: 0.6)) {
                    proxy.scrollTo(round ?? bracket.rounds.count, anchor: .center)
                }
            }
        }
    }

    private func matchCard(_ match: BrawlBracket.Match) -> some View {
        let isNext = bracket.nextMatch?.id == match.id
        return VStack(spacing: 0) {
            entrantRow(match.red, match: match, side: .player)
            Rectangle().fill(Theme.border).frame(height: 1)
            entrantRow(match.blue, match: match, side: .opponent)
        }
        .frame(width: Self.cardWidth, height: Self.cardHeight)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.surface.opacity(0.92)))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(isNext ? Theme.gold : Theme.border, lineWidth: isNext ? 2 : 1)
        )
        .shadow(color: isNext ? Theme.gold.opacity(0.45) : .clear, radius: 10)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func entrantRow(_ id: String?, match: BrawlBracket.Match, side: BattleSide) -> some View {
        let monster = monster(id)
        let isWinner = id != nil && match.winner == id
        let isLoser = id != nil && match.loser == id
        let picked = id != nil && championPick == id
        let canPick = !bracket.hasStarted && match.round == 0 && id != nil
        return Button {
            guard canPick, let id else { return }
            Haptics.selection()
            withAnimation(.spring(duration: 0.3)) { championPick = championPick == id ? nil : id }
        } label: {
            HStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(BrawlCorner.color(side))
                    .frame(width: 3, height: 22)
                if let monster {
                    MonsterArtView(monster: monster)
                        .frame(width: 26, height: 26)
                    Text(monster.name)
                        .font(AppFont.title(13))
                        .foregroundStyle(isWinner ? Theme.gold : Theme.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                } else {
                    Image(systemName: "questionmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Theme.textTertiary)
                        .frame(width: 26, height: 26)
                    Text("待定")
                        .font(AppFont.ui(12))
                        .foregroundStyle(Theme.textTertiary)
                }
                Spacer(minLength: 0)
                if picked {
                    Text("押")
                        .font(.system(size: 10, weight: .heavy, design: .rounded))
                        .foregroundStyle(Theme.ink)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Theme.goldGradient))
                        .transition(.movingParts.pop(Theme.gold))
                }
                if isWinner {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.success)
                        .transition(.movingParts.pop(Theme.success))
                }
            }
            .padding(.horizontal, 8)
            .frame(maxHeight: .infinity)
            .background(isWinner ? Theme.gold.opacity(0.12) : .clear)
            .opacity(isLoser ? 0.38 : 1)
        }
        .buttonStyle(.plain)
        .disabled(!canPick)
        .accessibilityLabel(Text(monster?.name ?? String(localized: "待定")))
        .accessibilityValue(Text(isWinner ? String(localized: "晉級") : isLoser ? String(localized: "淘汰") : ""))
        .accessibilityHint(canPick ? Text("點兩下押牠拿冠軍") : Text(verbatim: ""))
    }

    private func championColumn(height: CGFloat) -> some View {
        let champion = monster(bracket.champion)
        return VStack(spacing: 8) {
            Text("冠軍")
                .font(AppFont.title(13))
                .foregroundStyle(champion == nil ? Theme.textSecondary : Theme.gold)
            VStack(spacing: 8) {
                trophy(size: 44)
                if let champion {
                    MonsterArtView(monster: champion, floating: true)
                        .frame(width: 70, height: 70)
                        .transition(.movingParts.pop(Theme.gold))
                    Text(champion.name)
                        .font(AppFont.title(14))
                        .foregroundStyle(Theme.goldGradient)
                        .lineLimit(1)
                } else {
                    Text(verbatim: "?")
                        .font(AppFont.display(30))
                        .foregroundStyle(Theme.textTertiary)
                }
            }
            .frame(width: 110, height: height)
        }
    }

    @ViewBuilder
    private func trophy(size: CGFloat) -> some View {
        if let image = UIImage(named: "brawl_trophy") {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .frame(width: size * 1.6, height: size * 1.6)
                .shadow(color: Theme.gold.opacity(0.6), radius: 12)
        } else {
            Image(systemName: "trophy.fill")
                .font(.system(size: size))
                .foregroundStyle(Theme.goldGradient)
                .shadow(color: Theme.gold.opacity(0.6), radius: 12)
        }
    }

    // MARK: 操作

    private var controls: some View {
        VStack(spacing: 10) {
            if let ticker {
                Text(ticker)
                    .font(AppFont.story(15))
                    .foregroundStyle(Theme.textPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .glassCard(cornerRadius: 14)
                    .id(ticker)
                    .transition(.opacity)
            }
            if let next = bracket.nextMatch {
                let red = monster(next.red)?.name ?? ""
                let blue = monster(next.blue)?.name ?? ""
                Button {
                    watch(next)
                } label: {
                    Label("觀看\(red) vs \(blue)", systemImage: "play.fill")
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .buttonStyle(GoldButtonStyle())
                .disabled(simulating)
                HStack(spacing: 10) {
                    Button {
                        Task { await simulate(next) }
                    } label: {
                        Label("快轉這場", systemImage: "forward.fill")
                    }
                    .buttonStyle(GhostButtonStyle(height: 46))
                    Button {
                        Task { await simulateAll() }
                    } label: {
                        Label("全部快轉", systemImage: "forward.end.alt.fill")
                    }
                    .buttonStyle(GhostButtonStyle(height: 46))
                }
                .disabled(simulating)
            } else if bracket.isFinished {
                HStack(spacing: 10) {
                    Button("再辦一場") { restart() }
                        .buttonStyle(GhostButtonStyle())
                    Button("頒獎台") {
                        withAnimation(.spring(duration: 0.5)) { showChampion = true }
                    }
                    .buttonStyle(GoldButtonStyle())
                }
            }
        }
    }

    private func watch(_ match: BrawlBracket.Match) {
        guard let red = match.red, let blue = match.blue else { return }
        Haptics.impact(.medium)
        watchingMatch = match
        watching = BrawlMatchSetup(redID: red, blueID: blue, roundName: bracket.roundName(match.round))
    }

    /// 不看動畫，直接算出這場的勝負（經驗值照算）
    private func simulate(_ match: BrawlBracket.Match) async {
        guard !simulating else { return }
        simulating = true
        defer { simulating = false }
        await quickResolve(match)
        revealChampionIfNeeded()
    }

    private func simulateAll() async {
        guard !simulating else { return }
        simulating = true
        defer { simulating = false }
        while let next = bracket.nextMatch {
            await quickResolve(next)
            try? await Task.sleep(for: .seconds(0.55))
            if Task.isCancelled { return }
        }
        revealChampionIfNeeded()
    }

    private func quickResolve(_ match: BrawlBracket.Match) async {
        let red = monster(match.red)
        let blue = monster(match.blue)
        // 參賽者在比賽途中被送走或進化吸收了：另一隻直接晉級
        guard let red, let blue else {
            if let survivor = (red ?? blue)?.monsterID ?? match.red {
                decide(match, winner: survivor)
            }
            return
        }
        var engine = BattleEngine(player: [red.combatant()], opponent: [blue.combatant()], seed: .random(in: 1...UInt64.max))
        engine.autoPlay(maxTurns: Brawl.maxTurns)
        let winner = Brawl.decide(engine) == .player ? red : blue
        let loser = winner === red ? blue : red
        _ = app.recordBrawl(winner: winner, loser: loser, pickedWinner: nil, pickCandies: 0)
        SoundFX.shared.play(.hit)
        Haptics.rigid()
        decide(match, winner: winner.monsterID)
        withAnimation(.easeOut(duration: 0.25)) {
            ticker = String(localized: "\(bracket.roundName(match.round))：\(winner.name)擊敗了\(loser.name)")
        }
    }

    private func decide(_ match: BrawlBracket.Match, winner: String) {
        withAnimation(.spring(duration: 0.5)) {
            bracket.record(winner: winner, round: match.round, index: match.index)
        }
        if bracket.isFinished { recordChampion() }
    }

    /// 冠軍出爐就頒獎（只記一次）
    private func recordChampion() {
        guard championResult == nil, let championID = bracket.champion, let champion = monster(championID) else { return }
        championResult = app.recordBrawlChampion(
            champion, entrants: bracket.entrants.count,
            pickedChampion: championPick.map { $0 == championID }
        )
    }

    /// 觀戰畫面關掉、或快轉打完時，才把頒獎台推出來
    private func revealChampionIfNeeded() {
        guard bracket.isFinished, championResult != nil, !showChampion, watching == nil else { return }
        SoundFX.shared.play(.legendary)
        Haptics.success()
        withAnimation(.spring(duration: 0.6)) { showChampion = true }
        confetti += 1
    }

    private func restart() {
        Haptics.impact(.medium)
        withAnimation(.spring(duration: 0.45)) {
            bracket = BrawlBracket(entrants: bracket.entrants.shuffled())
            championPick = nil
            championResult = nil
            showChampion = false
            ticker = nil
        }
    }

    // MARK: 頒獎台

    private func championOverlay(_ champion: Monster) -> some View {
        let record = app.brawlRecord(for: champion.monsterID)
        return ZStack {
            Color.black.opacity(0.7).ignoresSafeArea()
                .overlay {
                    LightRays(color: Theme.goldLight)
                        .frame(width: 900, height: 900)
                        .opacity(0.55)
                        .offset(y: -200)
                        .allowsHitTesting(false)
                }
            ScrollView {
                VStack(spacing: 16) {
                    trophy(size: 64)
                        .padding(.top, 40)
                        .transition(.movingParts.pop(Theme.gold))
                    Text("背包盃冠軍")
                        .font(.system(size: 14, weight: .heavy, design: .rounded))
                        .tracking(4)
                        .foregroundStyle(Theme.goldGradient)
                    MonsterArtView(monster: champion, floating: true)
                        .frame(width: 170, height: 170)
                        .background(Circle().fill(Theme.gold.opacity(0.25)).blur(radius: 26))
                    Text(champion.name)
                        .font(AppFont.display(38))
                        .foregroundStyle(Theme.goldGradient)
                        .shadow(color: Theme.gold.opacity(0.7), radius: 16)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text("拿下第 \(record.titles) 座背包盃 · 內鬥 \(record.wins) 勝 \(record.losses) 敗")
                        .font(AppFont.story(15))
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.center)

                    if let result = championResult {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Image(systemName: "crown.fill").foregroundStyle(Theme.gold).frame(width: 22)
                                Text("冠軍獎勵").font(AppFont.ui(15)).foregroundStyle(Theme.textSecondary)
                                Spacer()
                                Text(verbatim: "+\(result.exp) EXP").font(AppFont.number(16)).foregroundStyle(Theme.goldGradient)
                            }
                            if let level = result.levelUp {
                                HStack {
                                    Image(systemName: "arrow.up.circle.fill").foregroundStyle(Theme.success).frame(width: 22)
                                    Text("\(champion.name) 升到 Lv \(level)！")
                                        .font(AppFont.title(15))
                                        .foregroundStyle(Theme.success)
                                    Spacer()
                                }
                            }
                            if let correct = result.pickCorrect {
                                HStack {
                                    Image(systemName: correct ? "checkmark.seal.fill" : "xmark.seal.fill")
                                        .foregroundStyle(correct ? Theme.success : Theme.textTertiary)
                                        .frame(width: 22)
                                    Group {
                                        if !correct {
                                            Text("押的冠軍沒拿下")
                                        } else if result.candyCapped && result.candies == 0 {
                                            Text("押中冠軍！今天的內鬥糖果已拿滿")
                                        } else {
                                            Text("押中冠軍！")
                                        }
                                    }
                                    .font(AppFont.ui(15))
                                    .foregroundStyle(Theme.textSecondary)
                                    Spacer()
                                    if result.candies > 0 { CandyCount(count: result.candies, size: 16) }
                                }
                            }
                        }
                        .padding(16)
                        .glassCard()
                    }

                    HStack(spacing: 12) {
                        Button("再辦一場") { restart() }
                            .buttonStyle(GhostButtonStyle())
                        Button("離開") { dismiss() }
                            .buttonStyle(GoldButtonStyle())
                    }
                    Button("看賽程表") {
                        withAnimation(.spring(duration: 0.4)) { showChampion = false }
                    }
                    .font(AppFont.ui(14))
                    .foregroundStyle(Theme.textSecondary)
                }
                .padding(.horizontal, 22)
                .padding(.bottom, 30)
            }
            .scrollIndicators(.hidden)
        }
    }
}
