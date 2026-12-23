import SwiftUI
import SwiftData
import TipKit
import Pow

/// 對戰開始需要的資料
struct BattleSetup: Identifiable {
    let id = UUID()
    var opponentName: String
    var opponentTitle: String
    var kind: OpponentKind
    var uid: String?
    var initial: String
    var color: Color
    var team: [MonsterSnapshot]
    /// 挑戰塔的樓層（一般對戰是 nil）
    var towerFloor: Int? = nil
    /// 頭像圖（NPC 有畫好的頭像就用，沒有就顯示字）
    var avatarImage: String? = nil

    /// 對手有多會打：新手亂出招，博士和高樓層會換人、架盾、算必殺
    var aiLevel: BattleAI.Level {
        BattleAI.level(kind: kind, towerFloor: towerFloor, teamLevel: team.map(\.level).max() ?? 1)
    }
}

struct BattleHubView: View {
    @Environment(AppModel.self) private var app
    @Query(sort: \Monster.dexNumber) private var monsters: [Monster]
    @Query(sort: \Friend.name) private var friends: [Friend]
    @Query(sort: \BattleLog.date, order: .reverse) private var logs: [BattleLog]
    @State private var showTeamEditor = false
    @State private var setup: BattleSetup?
    @State private var expandedLog: PersistentIdentifier?
    @State private var showTower = false
    @State private var showBrawl = false
    private let defenseTip = DefenseTeamTip()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                ScreenHeader(eyebrow: "BATTLE", title: String(localized: "對戰")) {
                    VStack(alignment: .trailing, spacing: 2) {
                        HStack(alignment: .firstTextBaseline, spacing: 3) {
                            CountUp(value: app.trainer.wins).font(AppFont.number(26)).foregroundStyle(Theme.textPrimary)
                            Text("勝").font(AppFont.title(14)).foregroundStyle(Theme.textSecondary)
                            CountUp(value: app.trainer.losses).font(AppFont.number(26)).foregroundStyle(Theme.textSecondary)
                            Text("敗").font(AppFont.title(14)).foregroundStyle(Theme.textSecondary)
                        }
                        let total = app.trainer.wins + app.trainer.losses
                        if total > 0 {
                            Text("勝率 \(Int((Double(app.trainer.wins) / Double(total) * 100).rounded()))%")
                                .font(AppFont.ui(12))
                                .foregroundStyle(Theme.gold)
                        }
                    }
                }

                teamCard
                    .entrance(0)

                towerCard
                    .entrance(1)

                brawlCard
                    .entrance(2)

                friendSection
                    .entrance(3)
                npcSection
                    .entrance(4)
                logSection
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 30)
        }
        .sheet(isPresented: $showTeamEditor) {
            TeamEditorSheet()
                .presentationDetents([.large])
                .themedSheetBackground()
        }
        .fullScreenCover(item: $setup) { setup in
            BattleView(setup: setup)
        }
        .fullScreenCover(isPresented: $showTower) {
            TowerView()
        }
        .fullScreenCover(isPresented: $showBrawl) {
            BrawlView()
        }
        .task { await app.loadFriends() }
    }

    // MARK: 我的隊伍

    private var teamCard: some View {
        let team = app.defenseTeam
        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("我的隊伍").font(AppFont.title(18)).foregroundStyle(Theme.textPrimary)
                    Text("出戰和防守都用這三隻").font(AppFont.ui(12)).foregroundStyle(Theme.textSecondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 0) {
                    Text("總戰力").font(AppFont.ui(11)).foregroundStyle(Theme.textSecondary)
                    CountUp(value: team.reduce(0) { $0 + $1.power }, delay: 0.2)
                        .font(AppFont.number(22))
                        .foregroundStyle(Theme.goldGradient)
                }
                Button("編輯") {
                    defenseTip.invalidate(reason: .actionPerformed)
                    showTeamEditor = true
                }
                .buttonStyle(PillButtonStyle())
                .disabled(monsters.isEmpty)
                .popoverTip(app.selectedTab == .battle && !monsters.isEmpty ? defenseTip : nil)
                .tipImageStyle(Theme.gold)
            }
            HStack(spacing: 10) {
                ForEach(0..<3, id: \.self) { index in
                    if index < team.count {
                        TeamSlot(monster: team[index], index: index)
                    } else {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(Theme.border, style: StrokeStyle(lineWidth: 1.2, dash: [5, 4]))
                            .frame(height: 136)
                            .overlay(Image(systemName: "plus").foregroundStyle(Theme.textTertiary))
                    }
                }
            }
            if monsters.isEmpty {
                Text("先去捕捉物靈，才能組隊對戰喔！")
                    .font(AppFont.ui(13))
                    .foregroundStyle(Theme.textSecondary)
            }
        }
        .padding(16)
        .glassCard(border: [Theme.gold.opacity(0.7), Theme.border.opacity(0.5), Theme.gold.opacity(0.3)])
    }

    // MARK: 挑戰塔

    private var towerCard: some View {
        let next = app.nextTowerFloor
        let progress = Double(app.trainer.towerBest) / Double(Tower.maxFloor)
        return Button {
            Haptics.tap()
            showTower = true
        } label: {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 7) {
                    Text("挑戰塔").font(AppFont.display(24)).foregroundStyle(.white)
                    if Tower.isBoss(next) && !app.isTowerComplete {
                        Image(systemName: "crown.fill").font(.system(size: 14)).foregroundStyle(Theme.goldLight)
                    }
                }
                Group {
                    if app.isTowerComplete {
                        Text("已登頂！50 層全部通過")
                    } else {
                        Text("下一層：第 \(next) 層 · Lv \(Tower.level(for: next))")
                    }
                }
                .font(AppFont.title(14))
                .foregroundStyle(Theme.goldLight)
                Text("每 5 層有守關者，通過可得經驗糖果")
                    .font(AppFont.ui(12))
                    .foregroundStyle(.white.opacity(0.75))
                    .frame(maxWidth: 190, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                HStack(spacing: 10) {
                    GrowingProgress(value: progress, delay: 0.35) { shown in
                        Capsule().fill(.white.opacity(0.16))
                            .overlay(alignment: .leading) {
                                GeometryReader { proxy in
                                    Capsule()
                                        .fill(Theme.goldGradient)
                                        .frame(width: max(8, proxy.size.width * max(0, min(1, shown))))
                                        .shadow(color: Theme.gold.opacity(0.7), radius: 5)
                                }
                            }
                    }
                    .frame(width: 130, height: 8)
                    Text(verbatim: "\(app.trainer.towerBest)/\(Tower.maxFloor)")
                        .font(AppFont.number(12, weight: .bold))
                        .foregroundStyle(.white.opacity(0.85))
                }
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: 164)
            .background { ArtBanner(image: "bg_tower", zoom: 0.92, focusY: 0.42, anchorX: 0.78, tint: Element.dark.color) }
            .bannerFrame([Element.dark.color, Theme.border.opacity(0.5), Theme.gold.opacity(0.6)], glow: Element.dark.color)
        }
        .buttonStyle(PressableStyle(scale: 0.98))
    }

    // MARK: 背包內鬥

    private var brawlCard: some View {
        let enabled = monsters.count >= 2
        // 擂台上站兩隻最強的，一紅一藍
        let fighters = Array(monsters.sorted { $0.power > $1.power }.prefix(2))
        return Button {
            Haptics.tap()
            showBrawl = true
        } label: {
            VStack(alignment: .leading, spacing: 5) {
                Text("背包內鬥").font(AppFont.display(24)).foregroundStyle(.white)
                Text(enabled ? String(localized: "讓自己的物靈互相切磋，猜中勝負拿糖果") : String(localized: "至少要有 2 隻物靈"))
                    .font(AppFont.ui(13))
                    .foregroundStyle(.white.opacity(0.85))
                    .frame(maxWidth: 160, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if enabled {
                    Text("單挑 · 淘汰賽 · 今天還有 \(app.brawlMatchesLeftToday) 場有經驗")
                        .font(AppFont.ui(11))
                        .foregroundStyle(.white.opacity(0.7))
                }
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: 164)
            .overlay(alignment: .bottomTrailing) {
                if enabled {
                    HStack(spacing: 2) {
                        ForEach(Array(fighters.enumerated()), id: \.element.monsterID) { index, monster in
                            LivingArt(trigger: 0, phase: Double(index) * 0.6) {
                                MonsterArtView(monster: monster, size: .tile)
                            }
                            .frame(width: 74, height: 74)
                            .background(alignment: .bottom) {
                                Ellipse()
                                    .fill((index == 0 ? BrawlCorner.red : BrawlCorner.blue).opacity(0.65))
                                    .frame(width: 62, height: 14)
                                    .blur(radius: 4)
                                    .offset(y: 5)
                            }
                        }
                    }
                    .overlay {
                        Text(verbatim: "VS")
                            .font(.system(size: 15, weight: .black, design: .rounded))
                            .italic()
                            .foregroundStyle(Theme.goldGradient)
                            .shadow(color: .black, radius: 3)
                            .offset(y: -26)
                    }
                    .padding(.trailing, 14)
                    .padding(.bottom, 34)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
            }
            .background { ArtBanner(image: "bg_brawl", zoom: 0.72, focusY: 0.5, anchorX: 0.74, tint: BrawlCorner.red) }
            .bannerFrame([BrawlCorner.red.opacity(0.9), Theme.border.opacity(0.4), BrawlCorner.blue.opacity(0.9)], glow: BrawlCorner.red)
        }
        .buttonStyle(PressableStyle(scale: 0.98))
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.55)
    }

    // MARK: 好友

    private var friendSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: String(localized: "挑戰好友")) {
                if app.isLoadingFriends { ProgressView().controlSize(.small).tint(Theme.gold) }
            }
            if !app.cloud.isSignedIn {
                hint(icon: "icloud.slash", text: String(localized: "離線模式不能挑戰好友。登入後就能和朋友非同步對戰。"))
            } else if friends.isEmpty {
                hint(icon: "person.2.badge.plus", text: String(localized: "還沒有好友。到「我的」分享你的好友碼吧！"))
            } else {
                ForEach(friends) { friend in
                    let remote = app.remoteFriends[friend.uid]
                    let team = remote?.defenseTeam ?? []
                    OpponentRow(
                        initial: String(friend.name.prefix(1)),
                        color: .avatar(for: friend.uid),
                        imageName: InitialAvatar.trainerImage(for: friend.uid),
                        name: friend.name,
                        subtitle: String(localized: "Lv \(friend.level) · 戰力 \(remote?.teamPower ?? friend.teamPower)"),
                        badge: nil,
                        isDoctor: false,
                        enabled: !team.isEmpty && !monsters.isEmpty,
                        disabledLabel: team.isEmpty ? String(localized: "尚無隊伍") : nil
                    ) {
                        setup = BattleSetup(
                            opponentName: friend.name, opponentTitle: String(localized: "好友"), kind: .friend, uid: friend.uid,
                            initial: String(friend.name.prefix(1)), color: .avatar(for: friend.uid), team: team,
                            avatarImage: InitialAvatar.trainerImage(for: friend.uid)
                        )
                    }
                }
            }
        }
    }

    // MARK: NPC

    private var npcSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: String(localized: "訓練場")) {
                Text("NPC 對手").font(AppFont.ui(12)).foregroundStyle(Theme.textSecondary)
            }
            ForEach(GameContent.npcTrainers) { npc in
                OpponentRow(
                    initial: npc.initial,
                    color: Color(hex: npc.colorHex),
                    imageName: npc.avatarImage,
                    name: npc.name,
                    subtitle: String(localized: "\(npc.title) · Lv \(npc.level) · 戰力 \(npc.teamPower)"),
                    badge: "NPC",
                    isDoctor: npc.isDoctor,
                    enabled: !monsters.isEmpty,
                    disabledLabel: nil
                ) {
                    setup = BattleSetup(
                        opponentName: npc.name, opponentTitle: npc.title, kind: npc.isDoctor ? .doctor : .npc, uid: nil,
                        initial: npc.initial, color: Color(hex: npc.colorHex), team: npc.team, avatarImage: npc.avatarImage
                    )
                }
            }
        }
    }

    // MARK: 戰報

    private var logSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: String(localized: "最近戰報"))
            if logs.isEmpty {
                hint(icon: "scroll", text: String(localized: "還沒有對戰紀錄。先挑戰小魚練練手吧！"))
            }
            ForEach(logs.prefix(8)) { log in
                BattleLogRow(log: log, expanded: expandedLog == log.persistentModelID)
                    .onTapGesture {
                        Haptics.selection()
                        withAnimation(.spring(duration: 0.35)) {
                            expandedLog = expandedLog == log.persistentModelID ? nil : log.persistentModelID
                        }
                    }
            }
        }
    }

    private func hint(icon: String, text: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 20)).foregroundStyle(Theme.gold)
            Text(text).font(AppFont.ui(14)).foregroundStyle(Theme.textSecondary)
            Spacer(minLength: 0)
        }
        .padding(14)
        .glassCard(cornerRadius: 18)
    }
}

// MARK: - 元件

private struct TeamSlot: View {
    let monster: Monster
    var index: Int
    @State private var poke = 0

    var body: some View {
        VStack(spacing: 4) {
            ZStack {
                ElementStage(element: monster.element, intensity: 0.7)
                LivingArt(trigger: poke, phase: Double(index) * 0.45) {
                    MonsterArtView(monster: monster)
                }
                .padding(.horizontal, 8)
                .padding(.top, 10)
                .padding(.bottom, 8)
            }
            .frame(height: 96)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(LinearGradient(colors: monster.rarity.gradientColors, startPoint: .top, endPoint: .bottom), lineWidth: 1.4)
            }
            .overlay(alignment: .topLeading) {
                // 出場順序
                Text(verbatim: "\(index + 1)")
                    .font(AppFont.number(11))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 20, height: 20)
                    .background(Circle().fill(Theme.goldGradient))
                    .padding(5)
            }
            .contentShape(Rectangle())
            .onTapGesture {
                poke += 1
                Haptics.soft()
                SoundFX.shared.play(.tap)
            }
            Text(monster.name)
                .font(AppFont.title(13))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            HStack(spacing: 4) {
                ElementDot(element: monster.element, size: 6)
                Text(verbatim: "Lv \(monster.level)")
                    .font(AppFont.number(11, weight: .semibold))
                    .foregroundStyle(Theme.textSecondary)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

struct OpponentRow: View {
    var initial: String
    var color: Color
    var imageName: String? = nil
    var name: String
    var subtitle: String
    var badge: String?
    var isDoctor: Bool
    var enabled: Bool
    var disabledLabel: String?
    var onChallenge: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            if isDoctor {
                DoctorAvatar(size: 50)
            } else {
                InitialAvatar(text: initial, color: color, size: 50, imageName: imageName)
            }
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(name).font(AppFont.title(17)).foregroundStyle(Theme.textPrimary)
                    if let badge {
                        Text(verbatim: badge)
                            .font(.system(size: 10, weight: .heavy, design: .rounded))
                            .foregroundStyle(isDoctor ? Theme.ink : Theme.textSecondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(isDoctor ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(Color.white.opacity(0.1))))
                    }
                }
                Text(subtitle)
                    .font(AppFont.ui(12))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Spacer(minLength: 4)
            Button {
                Haptics.impact(.medium)
                onChallenge()
            } label: {
                Text(disabledLabel ?? String(localized: "挑戰"))
            }
            .buttonStyle(PillButtonStyle(tint: isDoctor ? Theme.goldLight : Theme.gold, filled: isDoctor && enabled))
            .disabled(!enabled)
            .opacity(enabled ? 1 : 0.45)
        }
        .padding(12)
        .glassCard(cornerRadius: 20, border: isDoctor ? [Theme.goldLight, Theme.gold.opacity(0.3), Theme.goldDeep] : nil)
        .shineSweep(isDoctor && enabled, cornerRadius: 20, period: 6, opacity: 0.22)
        .scrollRise()
    }
}

private struct BattleLogRow: View {
    let log: BattleLog
    var expanded: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Text(log.didWin ? "勝" : "敗")
                    .font(AppFont.display(18))
                    .foregroundStyle(log.didWin ? Theme.ink : Theme.textPrimary)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(log.didWin ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(Color.white.opacity(0.1))))
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(log.isDefense ? "防守 vs \(log.opponentName)" : "vs \(log.opponentName)")
                            .font(AppFont.title(16))
                            .foregroundStyle(Theme.textPrimary)
                        if log.opponentKind != .friend {
                            Text(verbatim: "NPC")
                                .font(.system(size: 9, weight: .heavy, design: .rounded))
                                .foregroundStyle(Theme.textSecondary)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Capsule().fill(Color.white.opacity(0.1)))
                        }
                    }
                    Text(log.date, format: .relative(presentation: .named))
                        .font(AppFont.ui(12))
                        .foregroundStyle(Theme.textTertiary)
                }
                Spacer()
                Text(verbatim: "\(log.myKOs) : \(log.theirKOs)")
                    .font(AppFont.number(20))
                    .foregroundStyle(log.didWin ? Theme.gold : Theme.textSecondary)
            }
            Text(log.narrative)
                .font(AppFont.story(15))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(expanded ? nil : 2)
                .fixedSize(horizontal: false, vertical: true)
            if expanded && !log.myTeamNames.isEmpty {
                HStack(alignment: .top) {
                    teamColumn(title: String(localized: "我方"), names: log.myTeamNames)
                    Spacer()
                    teamColumn(title: String(localized: "對手"), names: log.theirTeamNames)
                }
                .transition(.opacity)
            }
        }
        .padding(14)
        .glassCard(cornerRadius: 20)
        .contentShape(Rectangle())
    }

    private func teamColumn(title: String, names: [String]) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(AppFont.title(12)).foregroundStyle(Theme.gold)
            ForEach(names, id: \.self) { Text($0).font(AppFont.ui(13)).foregroundStyle(Theme.textPrimary) }
        }
    }
}

// MARK: - 編輯隊伍

struct TeamEditorSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Monster.dexNumber) private var monsters: [Monster]
    @State private var selected: [String] = []

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                Button("取消") { dismiss() }.foregroundStyle(Theme.textSecondary)
                Spacer()
                Text("選擇 3 隻出戰").font(AppFont.title(18))
                Spacer()
                Button("儲存") {
                    app.setDefense(selected)
                    Haptics.success()
                    dismiss()
                }
                .font(AppFont.title(16))
                .foregroundStyle(Theme.gold)
                .disabled(selected.isEmpty)
            }
            .padding(.horizontal, 20)
            .padding(.top, 18)

            HStack(spacing: 10) {
                ForEach(0..<3, id: \.self) { index in
                    let monster = index < selected.count ? monsters.first { $0.monsterID == selected[index] } : nil
                    ZStack {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(Theme.surface.opacity(0.6))
                            .strokeBorder(monster == nil ? Theme.border : Theme.gold, style: StrokeStyle(lineWidth: 1.2, dash: monster == nil ? [5, 4] : []))
                        if let monster {
                            VStack(spacing: 2) {
                                MonsterArtView(monster: monster).frame(height: 54)
                                Text(monster.name).font(AppFont.title(12)).lineLimit(1)
                            }
                            .padding(6)
                            .transition(.movingParts.pop(Theme.gold))
                        } else {
                            Text(verbatim: "\(index + 1)").font(AppFont.number(20)).foregroundStyle(Theme.textTertiary)
                        }
                    }
                    .frame(height: 90)
                }
            }
            .padding(.horizontal, 20)

            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 10)], spacing: 10) {
                    ForEach(monsters.sorted { $0.power > $1.power }) { monster in
                        let order = selected.firstIndex(of: monster.monsterID)
                        Button {
                            Haptics.selection()
                            withAnimation(.spring(duration: 0.3)) {
                                if let order { selected.remove(at: order) } else if selected.count < 3 { selected.append(monster.monsterID) }
                            }
                        } label: {
                            VStack(spacing: 4) {
                                ZStack(alignment: .topTrailing) {
                                    ZStack {
                                        ElementStage(element: monster.element, intensity: 0.6)
                                        MonsterArtView(monster: monster).padding(10)
                                    }
                                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                    if let order {
                                        Text(verbatim: "\(order + 1)")
                                            .font(AppFont.number(13))
                                            .foregroundStyle(Theme.ink)
                                            .frame(width: 22, height: 22)
                                            .background(Circle().fill(Theme.goldGradient))
                                            .padding(5)
                                    }
                                }
                                .frame(height: 86)
                                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(order != nil ? Theme.gold : .clear, lineWidth: 2))
                                Text(monster.name).font(AppFont.title(13)).foregroundStyle(Theme.textPrimary).lineLimit(1)
                                Text(verbatim: "Lv \(monster.level) · \(monster.power)")
                                    .font(AppFont.number(11, weight: .semibold))
                                    .foregroundStyle(Theme.textSecondary)
                            }
                        }
                        .buttonStyle(PressableStyle())
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 20)
            }
        }
        .foregroundStyle(Theme.textPrimary)
        .onAppear { selected = app.defenseTeam.map(\.monsterID) }
    }
}
