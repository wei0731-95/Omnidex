import SwiftUI
import SwiftData
import Pow

/// 背包內鬥：自己的物靈互相切磋。單挑可以猜勝負，淘汰賽可以押冠軍，還有內鬥排行。
struct BrawlView: View {
    enum Mode: Hashable, CaseIterable {
        case duel, cup, ranking

        var title: LocalizedStringResource {
            switch self {
            case .duel: "單挑"
            case .cup: "淘汰賽"
            case .ranking: "排行"
            }
        }

        var symbol: String {
            switch self {
            case .duel: "figure.fencing"
            case .cup: "trophy.fill"
            case .ranking: "list.number"
            }
        }
    }

    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Monster.dexNumber) private var monsters: [Monster]
    @State private var mode: Mode = .duel
    @Namespace private var modeNamespace

    // 單挑
    @State private var redID: String?
    @State private var blueID: String?
    @State private var activeSide: BattleSide = .player
    @State private var redWinRate: Double?
    @State private var match: BrawlMatchSetup?

    // 淘汰賽
    @State private var cupSize = 4
    @State private var cupSelected: [String] = []
    @State private var cup: CupSetup?

    struct CupSetup: Identifiable {
        let id = UUID()
        var entrants: [String]
    }

    private var ranked: [Monster] { monsters.sorted { $0.power > $1.power } }

    var body: some View {
        ZStack {
            StarfieldBackground(accent: BrawlCorner.red)

            VStack(spacing: 0) {
                header
                modePicker
                    .padding(.horizontal, 20)
                    .padding(.bottom, 10)
                ScrollView {
                    Group {
                        switch mode {
                        case .duel: duelContent
                        case .cup: cupContent
                        case .ranking: rankingContent
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 30)
                }
                .scrollIndicators(.hidden)
            }
        }
        .fullScreenCover(item: $match) { setup in
            BrawlMatchView(setup: setup)
        }
        .fullScreenCover(item: $cup) { setup in
            BrawlCupBoardView(entrants: setup.entrants)
        }
        .preferredColorScheme(.dark)
        .onAppear(perform: autoFillDuel)
    }

    // MARK: 上方

    private var header: some View {
        HStack(alignment: .center) {
            CircleIconButton(systemName: "xmark", size: 40) { dismiss() }
                .accessibilityLabel(Text("關閉"))
            Spacer()
            VStack(spacing: 0) {
                Text(verbatim: "BRAWL")
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .tracking(4)
                    .foregroundStyle(Theme.goldGradient)
                Text("背包內鬥")
                    .font(AppFont.display(26))
                    .foregroundStyle(Theme.textPrimary)
            }
            Spacer()
            CandyCount(count: app.trainer.candies, size: 15)
                .frame(minWidth: 40, alignment: .trailing)
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 12)
    }

    private var modePicker: some View {
        HStack(spacing: 4) {
            ForEach(Mode.allCases, id: \.self) { item in
                Button {
                    Haptics.selection()
                    withAnimation(.spring(duration: 0.35)) { mode = item }
                } label: {
                    Label { Text(item.title) } icon: { Image(systemName: item.symbol) }
                        .font(AppFont.title(14))
                        .foregroundStyle(mode == item ? Theme.ink : Theme.textSecondary)
                        .frame(maxWidth: .infinity, minHeight: 38)
                        .background {
                            if mode == item {
                                Capsule().fill(Theme.goldGradient)
                                    .matchedGeometryEffect(id: "mode", in: modeNamespace)
                            }
                        }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(mode == item ? .isSelected : [])
            }
        }
        .padding(4)
        .background(Capsule().fill(Theme.surface.opacity(0.85)))
        .overlay(Capsule().strokeBorder(Theme.border, lineWidth: 1))
    }

    // MARK: 單挑

    private var duelContent: some View {
        VStack(alignment: .leading, spacing: 18) {
            if monsters.count < 2 {
                hint(icon: "pawprint", text: String(localized: "至少要有 2 隻物靈才能內鬥。先去捕捉吧！"))
            } else {
                duelStage
                if redID != nil && blueID != nil { pickPanel }
                dailyStatus
                SectionTitle(title: String(localized: "選物靈放進\(BrawlCorner.label(activeSide))")) {
                    Button {
                        randomDuel()
                    } label: {
                        Label("隨機配對", systemImage: "dice.fill")
                    }
                    .buttonStyle(PillButtonStyle())
                }
                monsterGrid { monster in
                    let side: BattleSide? = monster.monsterID == redID ? .player : monster.monsterID == blueID ? .opponent : nil
                    BrawlMonsterTile(
                        monster: monster, record: app.brawlRecord(for: monster.monsterID),
                        badge: side.map { BrawlCorner.label($0) }, badgeColor: side.map(BrawlCorner.color) ?? Theme.gold
                    ) {
                        assign(monster.monsterID)
                    }
                }
            }
        }
        .task(id: oddsKey) { await computeOdds() }
    }

    private var duelStage: some View {
        VStack(spacing: 14) {
            HStack(spacing: 8) {
                cornerSlot(.player)
                Text(verbatim: "VS")
                    .font(.system(size: 26, weight: .black, design: .rounded).italic())
                    .foregroundStyle(Theme.goldGradient)
                    .shadow(color: Theme.gold.opacity(0.6), radius: 8)
                cornerSlot(.opponent)
            }
            if redID != nil && blueID != nil {
                oddsBar
            }
        }
        .padding(14)
        .glassCard(border: [BrawlCorner.red.opacity(0.6), Theme.border.opacity(0.4), BrawlCorner.blue.opacity(0.6)])
    }

    private func cornerSlot(_ side: BattleSide) -> some View {
        let id = side == .player ? redID : blueID
        let monster = id.flatMap { id in monsters.first { $0.monsterID == id } }
        let tint = BrawlCorner.color(side)
        let active = activeSide == side
        return Button {
            Haptics.selection()
            withAnimation(.spring(duration: 0.3)) { activeSide = side }
        } label: {
            VStack(spacing: 6) {
                Text(BrawlCorner.label(side))
                    .font(AppFont.title(13))
                    .foregroundStyle(tint)
                ZStack {
                    if let monster {
                        ElementStage(element: monster.element, intensity: 0.6)
                        MonsterArtView(monster: monster)
                            .scaleEffect(x: side == .player ? -1 : 1)
                            .padding(10)
                            .id(monster.monsterID)
                            .transition(.movingParts.pop(tint))
                    } else {
                        Image(systemName: "plus")
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundStyle(tint.opacity(0.8))
                    }
                }
                .frame(height: 104)
                .frame(maxWidth: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(active ? tint : Theme.border, style: StrokeStyle(lineWidth: active ? 2 : 1.2, dash: monster == nil ? [5, 4] : []))
                )
                .shadow(color: active ? tint.opacity(0.5) : .clear, radius: 10)
                Text(monster?.name ?? String(localized: "點下方選擇"))
                    .font(AppFont.title(14))
                    .foregroundStyle(monster == nil ? Theme.textTertiary : Theme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if let monster {
                    Text(verbatim: "Lv \(monster.level) · \(monster.power)")
                        .font(AppFont.number(11, weight: .semibold))
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(PressableStyle(scale: 0.97))
        .accessibilityLabel(Text("\(BrawlCorner.label(side))：\(monster?.name ?? String(localized: "空位"))"))
    }

    private var oddsBar: some View {
        VStack(spacing: 6) {
            HStack {
                Text("勝率預測").font(AppFont.ui(12)).foregroundStyle(Theme.textSecondary)
                Spacer()
                if redWinRate == nil {
                    ProgressView().controlSize(.mini).tint(Theme.gold)
                }
            }
            GeometryReader { proxy in
                let rate = redWinRate ?? 0.5
                HStack(spacing: 2) {
                    Capsule().fill(BrawlCorner.red)
                        .frame(width: max(6, (proxy.size.width - 2) * rate))
                    Capsule().fill(BrawlCorner.blue)
                }
                .opacity(redWinRate == nil ? 0.35 : 1)
            }
            .frame(height: 10)
            HStack {
                Text(verbatim: redWinRate.map { "\(Int(($0 * 100).rounded()))%" } ?? "—")
                    .font(AppFont.number(15))
                    .foregroundStyle(BrawlCorner.red)
                Spacer()
                Text(verbatim: redWinRate.map { "\(100 - Int(($0 * 100).rounded()))%" } ?? "—")
                    .font(AppFont.number(15))
                    .foregroundStyle(BrawlCorner.blue)
            }
            .contentTransition(.numericText())
        }
        .accessibilityElement(children: .combine)
    }

    private var pickPanel: some View {
        VStack(spacing: 10) {
            HStack {
                Text("猜猜誰會贏？").font(AppFont.title(17)).foregroundStyle(Theme.textPrimary)
                Spacer()
                if app.brawlCandiesLeftToday == 0 {
                    Text("今天的內鬥糖果已拿滿").font(AppFont.ui(12)).foregroundStyle(Theme.textTertiary)
                }
            }
            HStack(spacing: 10) {
                pickButton(.player)
                pickButton(.opponent)
            }
            Button {
                Haptics.impact(.medium)
                startDuel(pick: nil)
            } label: {
                Label("不押，直接開打", systemImage: "play.fill")
            }
            .buttonStyle(GhostButtonStyle(height: 48))
            .disabled(redWinRate == nil)
        }
    }

    private func pickButton(_ side: BattleSide) -> some View {
        let id = side == .player ? redID : blueID
        let name = id.flatMap { id in monsters.first { $0.monsterID == id }?.name } ?? ""
        let rate = redWinRate.map { side == .player ? $0 : 1 - $0 }
        let candies = rate.map(Brawl.candies(forPickWinRate:)) ?? 0
        let tint = BrawlCorner.color(side)
        return Button {
            Haptics.impact(.medium)
            startDuel(pick: side)
        } label: {
            VStack(spacing: 4) {
                Text("押\(name)")
                    .font(AppFont.title(15))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                HStack(spacing: 4) {
                    if let rate {
                        switch Brawl.odds(forWinRate: rate) {
                        case .favorite: Text("熱門 · 沒有糖果")
                        case .even: Text("五五波")
                        case .underdog: Text("冷門")
                        }
                    }
                    if candies > 0 {
                        CandyCount(count: candies, size: 12)
                    }
                }
                .font(AppFont.ui(11))
                .foregroundStyle(Theme.textSecondary)
            }
            .frame(maxWidth: .infinity, minHeight: 62)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(tint.opacity(0.14)))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(tint.opacity(0.8), lineWidth: 1.5))
        }
        .buttonStyle(PressableStyle(scale: 0.96))
        .disabled(redWinRate == nil)
        .opacity(redWinRate == nil ? 0.5 : 1)
    }

    private var dailyStatus: some View {
        HStack(spacing: 14) {
            Label {
                Text("今天還有 \(app.brawlMatchesLeftToday) 場有經驗")
            } icon: {
                Image(systemName: "sparkles").foregroundStyle(Theme.gold)
            }
            Spacer(minLength: 4)
            HStack(spacing: 4) {
                CandyIcon(size: 13)
                Text(verbatim: "\(Brawl.dailyCandyCap - app.brawlCandiesLeftToday)/\(Brawl.dailyCandyCap)")
                    .font(AppFont.number(12, weight: .bold))
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("今天已拿 \(Brawl.dailyCandyCap - app.brawlCandiesLeftToday) 顆內鬥糖果"))
        }
        .font(AppFont.ui(12))
        .foregroundStyle(Theme.textSecondary)
        .padding(.horizontal, 4)
    }

    /// 勝率跟著兩邊的物靈與等級重算
    private var oddsKey: String {
        func key(_ id: String?) -> String {
            guard let id, let m = monsters.first(where: { $0.monsterID == id }) else { return "-" }
            return "\(id)@\(m.level)/\(m.evolutionStage)"
        }
        return key(redID) + "|" + key(blueID)
    }

    private func computeOdds() async {
        redWinRate = nil
        guard let red = monsters.first(where: { $0.monsterID == redID }),
              let blue = monsters.first(where: { $0.monsterID == blueID }) else { return }
        let redFighter = red.combatant()
        let blueFighter = blue.combatant()
        let seed = StableHash.of(red.monsterID + "|" + blue.monsterID)
        let rate = await Task.detached(priority: .userInitiated) {
            Brawl.winRate(red: [redFighter], blue: [blueFighter], seed: seed)
        }.value
        guard !Task.isCancelled else { return }
        withAnimation(.spring(duration: 0.5)) { redWinRate = rate }
    }

    private func assign(_ id: String) {
        Haptics.selection()
        withAnimation(.spring(duration: 0.3)) {
            // 已經在另一角就換過來
            if activeSide == .player {
                if blueID == id { blueID = redID }
                redID = id
            } else {
                if redID == id { redID = blueID }
                blueID = id
            }
            if activeSide == .player && blueID == nil {
                activeSide = .opponent
            } else if activeSide == .opponent && redID == nil {
                activeSide = .player
            }
        }
    }

    private func randomDuel() {
        let pool = monsters.map(\.monsterID).shuffled()
        guard pool.count >= 2 else { return }
        Haptics.impact(.medium)
        withAnimation(.spring(duration: 0.35)) {
            redID = pool[0]
            blueID = pool[1]
        }
    }

    /// 第一次打開：紅角放最強的、藍角放第二強的，馬上就能開打
    private func autoFillDuel() {
        guard redID == nil, blueID == nil, ranked.count >= 2 else { return }
        redID = ranked[0].monsterID
        blueID = ranked[1].monsterID
        activeSide = .opponent
    }

    private func startDuel(pick: BattleSide?) {
        guard let redID, let blueID else { return }
        let pickRate = pick.flatMap { side in redWinRate.map { side == .player ? $0 : 1 - $0 } }
        match = BrawlMatchSetup(
            redID: redID, blueID: blueID, pick: pick,
            pickCandies: pickRate.map(Brawl.candies(forPickWinRate:)) ?? 0,
            redWinRate: redWinRate
        )
    }

    // MARK: 淘汰賽

    private var cupContent: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    Image(systemName: "trophy.fill")
                        .font(.system(size: 28))
                        .foregroundStyle(Theme.goldGradient)
                        .shadow(color: Theme.gold.opacity(0.6), radius: 8)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("背包盃淘汰賽").font(AppFont.title(18)).foregroundStyle(Theme.textPrimary)
                        Text("選好參賽者，隨機抽籤排賽程，一路打到冠軍。開打前押中冠軍有糖果。")
                            .font(AppFont.ui(12))
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                HStack(spacing: 10) {
                    sizeButton(4)
                    sizeButton(8)
                }
            }
            .padding(16)
            .glassCard(border: [Theme.gold.opacity(0.7), Theme.border.opacity(0.5), Theme.gold.opacity(0.3)])

            if monsters.count < 4 {
                hint(icon: "person.3", text: String(localized: "至少要有 4 隻物靈才能辦淘汰賽。"))
            } else {
                SectionTitle(title: String(localized: "已選 \(cupSelected.count) / \(cupSize)")) {
                    Button {
                        randomCup()
                    } label: {
                        Label("隨機選", systemImage: "dice.fill")
                    }
                    .buttonStyle(PillButtonStyle())
                }
                monsterGrid { monster in
                    let order = cupSelected.firstIndex(of: monster.monsterID)
                    BrawlMonsterTile(
                        monster: monster, record: app.brawlRecord(for: monster.monsterID),
                        badge: order.map { "\($0 + 1)" }, badgeColor: Theme.gold
                    ) {
                        toggleCup(monster.monsterID)
                    }
                }
                Button {
                    Haptics.impact(.heavy)
                    cup = CupSetup(entrants: cupSelected.shuffled())
                } label: {
                    Label("抽籤排賽程", systemImage: "shuffle")
                }
                .buttonStyle(GoldButtonStyle())
                .disabled(cupSelected.count != cupSize)
                .padding(.top, 4)
            }
        }
        .onChange(of: cupSize) { _, size in
            if cupSelected.count > size { cupSelected = Array(cupSelected.prefix(size)) }
        }
    }

    private func sizeButton(_ size: Int) -> some View {
        let enabled = monsters.count >= size
        let selected = cupSize == size
        return Button {
            Haptics.selection()
            withAnimation(.spring(duration: 0.3)) { cupSize = size }
        } label: {
            VStack(spacing: 2) {
                Text(size == 4 ? "4 強" : "8 強")
                    .font(AppFont.title(16))
                Text("押中冠軍 ×\(Brawl.championCandies(entrants: size))")
                .font(AppFont.ui(11))
                .foregroundStyle(selected ? Theme.ink.opacity(0.7) : Theme.textSecondary)
            }
            .foregroundStyle(selected ? Theme.ink : Theme.textPrimary)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(selected ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(Theme.surface.opacity(0.8))))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(selected ? Theme.goldLight : Theme.border, lineWidth: 1))
        }
        .buttonStyle(PressableStyle(scale: 0.96))
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.4)
    }

    private func toggleCup(_ id: String) {
        Haptics.selection()
        withAnimation(.spring(duration: 0.3)) {
            if let index = cupSelected.firstIndex(of: id) {
                cupSelected.remove(at: index)
            } else if cupSelected.count < cupSize {
                cupSelected.append(id)
            }
        }
    }

    private func randomCup() {
        guard monsters.count >= cupSize else { return }
        Haptics.impact(.medium)
        withAnimation(.spring(duration: 0.35)) {
            cupSelected = Array(monsters.map(\.monsterID).shuffled().prefix(cupSize))
        }
    }

    // MARK: 排行

    private var rankingContent: some View {
        let rows = monsters
            .map { RankEntry(monster: $0, record: app.brawlRecord(for: $0.monsterID)) }
            .filter { $0.record.matches > 0 }
            .sorted {
                ($0.record.titles, $0.record.wins, -$0.record.losses) > ($1.record.titles, $1.record.wins, -$1.record.losses)
            }
        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                statTile(value: app.trainer.brawlCorrectPicks, label: String(localized: "猜中次數"), icon: "eye.fill")
                statTile(value: app.trainer.brawlTournaments, label: String(localized: "辦過的淘汰賽"), icon: "trophy.fill")
            }
            SectionTitle(title: String(localized: "內鬥王排行")) {
                Text("冠軍數 → 勝場").font(AppFont.ui(12)).foregroundStyle(Theme.textTertiary)
            }
            if rows.isEmpty {
                hint(icon: "list.number", text: String(localized: "還沒有內鬥紀錄。先來一場單挑吧！"))
            } else {
                ForEach(Array(rows.prefix(20).enumerated()), id: \.element.id) { index, row in
                    rankRow(rank: index + 1, monster: row.monster, record: row.record)
                }
            }
        }
    }

    private func statTile(value: Int, label: String, icon: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: icon).foregroundStyle(Theme.gold)
            Text(verbatim: "\(value)").font(AppFont.number(24)).foregroundStyle(Theme.textPrimary)
            Text(label).font(AppFont.ui(12)).foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .glassCard(cornerRadius: 18)
        .accessibilityElement(children: .combine)
    }

    private func rankRow(rank: Int, monster: Monster, record: BrawlRecord) -> some View {
        HStack(spacing: 12) {
            Text(verbatim: "\(rank)")
                .font(AppFont.number(rank <= 3 ? 20 : 16))
                .foregroundStyle(rank <= 3 ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(Theme.textTertiary))
                .frame(width: 28)
            ZStack {
                ElementStage(element: monster.element, intensity: 0.5)
                MonsterArtView(monster: monster).padding(5)
            }
            .frame(width: 50, height: 50)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(monster.name).font(AppFont.title(16)).foregroundStyle(Theme.textPrimary).lineLimit(1)
                Text("\(record.wins) 勝 \(record.losses) 敗 · 勝率 \(Int((Double(record.wins) / Double(max(1, record.matches)) * 100).rounded()))%")
                    .font(AppFont.ui(12))
                    .foregroundStyle(Theme.textSecondary)
            }
            Spacer(minLength: 4)
            if record.titles > 0 {
                HStack(spacing: 3) {
                    Image(systemName: "trophy.fill").foregroundStyle(Theme.goldGradient)
                    Text(verbatim: "×\(record.titles)").font(AppFont.number(14)).foregroundStyle(Theme.gold)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("冠軍 \(record.titles) 次"))
            }
        }
        .padding(12)
        .glassCard(cornerRadius: 18, border: rank == 1 ? [Theme.goldLight, Theme.gold.opacity(0.3), Theme.goldDeep] : nil)
        .accessibilityElement(children: .combine)
    }

    private struct RankEntry: Identifiable {
        let monster: Monster
        let record: BrawlRecord
        var id: String { monster.monsterID }
    }

    // MARK: 共用

    private func monsterGrid<Tile: View>(@ViewBuilder tile: @escaping (Monster) -> Tile) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 98), spacing: 10, alignment: .top)], spacing: 10) {
            ForEach(ranked) { monster in
                tile(monster)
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

// MARK: - 物靈格子

struct BrawlMonsterTile: View {
    let monster: Monster
    var record: BrawlRecord
    var badge: String?
    var badgeColor: Color = Theme.gold
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                ZStack(alignment: .topTrailing) {
                    ZStack {
                        ElementStage(element: monster.element, intensity: 0.6)
                        MonsterArtView(monster: monster).padding(10)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    if let badge {
                        Text(badge)
                            .font(AppFont.title(11))
                            .foregroundStyle(Theme.ink)
                            .padding(.horizontal, 7)
                            .frame(height: 22)
                            .background(Capsule().fill(badgeColor))
                            .padding(5)
                            .transition(.movingParts.pop(badgeColor))
                    }
                    if record.titles > 0 {
                        Image(systemName: "trophy.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(Theme.goldGradient)
                            .padding(6)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                    }
                }
                .frame(height: 86)
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(badge != nil ? badgeColor : .clear, lineWidth: 2))
                Text(monster.name).font(AppFont.title(13)).foregroundStyle(Theme.textPrimary).lineLimit(1)
                Text(verbatim: "Lv \(monster.level) · \(monster.power)")
                    .font(AppFont.number(11, weight: .semibold))
                    .foregroundStyle(Theme.textSecondary)
                if record.matches > 0 {
                    Text("\(record.wins) 勝 \(record.losses) 敗")
                        .font(AppFont.ui(10))
                        .foregroundStyle(Theme.textTertiary)
                }
            }
        }
        .buttonStyle(PressableStyle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(badge != nil ? .isSelected : [])
    }
}
