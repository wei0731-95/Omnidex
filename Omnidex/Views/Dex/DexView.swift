import SwiftUI
import SwiftData
import TipKit
import Pow

struct DexView: View {
    @Environment(AppModel.self) private var app
    @Query(sort: \Monster.dexNumber) private var monsters: [Monster]
    @State private var elementFilter: Element?
    @State private var materialFilter: Material?
    @State private var rarityFilter: Rarity?
    @State private var sort: DexSort = .number
    @State private var showFilters = false
    @State private var path: [String] = []
    @State private var giftTarget: MonsterRef?
    @State private var evolveTarget: Monster?
    @State private var shareTarget: Monster?
    @State private var query = ""
    @State private var isSearching = false
    @FocusState private var searchFocused: Bool
    @State private var showPartner = false
    /// 小卡放大成詳細頁、夥伴卡放大成夥伴時光
    @Namespace private var zoom
    private let giftTip = GiftTip()

    enum DexSort: String, CaseIterable, Identifiable {
        case number, newest, rarity, level, power
        var id: String { rawValue }
        var title: LocalizedStringKey {
            switch self {
            case .number: "編號"
            case .newest: "最新"
            case .rarity: "稀有度"
            case .level: "等級"
            case .power: "戰力"
            }
        }
    }

    private var filtered: [Monster] {
        let text = query.trimmingCharacters(in: .whitespaces)
        let list = monsters.filter { m in
            (elementFilter == nil || m.element == elementFilter)
                && (materialFilter == nil || m.material == materialFilter)
                && (rarityFilter == nil || m.rarity == rarityFilter)
                && (text.isEmpty || matches(m, text))
        }
        switch sort {
        case .number: return list
        case .newest: return list.sorted { $0.capturedAt > $1.capturedAt }
        case .rarity: return list.sorted { ($0.rarity, $0.rarityScore) > ($1.rarity, $1.rarityScore) }
        case .level: return list.sorted { $0.level > $1.level }
        case .power: return list.sorted { $0.power > $1.power }
        }
    }

    /// 名字、種類、原本的物品、捕捉地點都可以搜
    private func matches(_ monster: Monster, _ text: String) -> Bool {
        monster.name.localizedStandardContains(text)
            || monster.species.localizedStandardContains(text)
            || monster.displaySourceName.localizedStandardContains(text)
            || (monster.placeName?.localizedStandardContains(text) ?? false)
    }

    private static let partnerZoomID = "partner-hero"

    /// 搜尋或篩選時收起來，讓結果往上靠
    private var heroPartner: Monster? {
        guard !isSearching, elementFilter == nil, materialFilter == nil, rarityFilter == nil else { return nil }
        return monsters.first { $0.monsterID == app.trainer.partnerID } ?? monsters.max { $0.power < $1.power }
    }

    private let columns = [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)]

    var body: some View {
        // 每次重畫只算一次（以前排序和進化判斷會重複做好幾次）
        let list = filtered
        let sameLabel = Dictionary(grouping: monsters, by: \.sourceLabel).mapValues(\.count)
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ScreenHeader(eyebrow: "OMNIDEX", title: String(localized: "我的圖鑑")) {
                        VStack(alignment: .trailing, spacing: 0) {
                            CountUp(value: monsters.count)
                                .font(AppFont.number(34))
                                .foregroundStyle(Theme.textPrimary)
                            Text("已收集")
                                .font(AppFont.ui(14))
                                .foregroundStyle(Theme.textSecondary)
                        }
                    }

                    TipView(giftTip)
                        .tipBackground(Theme.surface.opacity(0.9))
                        .tipImageStyle(Theme.gold)
                        .tint(Theme.gold)

                    // 沒有在找東西時，最上面是今日夥伴
                    if let partner = heroPartner {
                        Button {
                            Haptics.impact(.medium)
                            showPartner = true
                        } label: {
                            PartnerHeroCard(partner: partner)
                        }
                        .buttonStyle(PressableStyle(scale: 0.97))
                        .matchedTransitionSource(id: Self.partnerZoomID, in: zoom) { source in
                            source.clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                        }
                        .entrance(0)
                        .transition(.scale(scale: 0.92, anchor: .top).combined(with: .opacity))
                    }

                    filterBar
                        .entrance(1)

                    if isSearching {
                        searchField
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }

                    if monsters.isEmpty {
                        EmptyDexView()
                            .padding(.top, 30)
                    } else if list.isEmpty {
                        Text("沒有符合條件的物靈")
                            .font(AppFont.ui(15))
                            .foregroundStyle(Theme.textSecondary)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 40)
                    } else {
                        LazyVGrid(columns: columns, spacing: 14) {
                            ForEach(Array(list.enumerated()), id: \.element.persistentModelID) { index, monster in
                                Button {
                                    Haptics.tap()
                                    path.append(monster.monsterID)
                                } label: {
                                    MonsterTile(
                                        monster: monster,
                                        canEvolve: Progression.canEvolve(stage: monster.evolutionStage, sameLabelOthers: (sameLabel[monster.sourceLabel] ?? 1) - 1),
                                        isPartner: app.trainer.partnerID == monster.monsterID
                                    )
                                }
                                .buttonStyle(PressableStyle())
                                .matchedTransitionSource(id: monster.monsterID, in: zoom) { source in
                                    source.clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                                }
                                .contextMenu { menu(for: monster) } preview: {
                                    MonsterTile(monster: monster, canEvolve: false, isPartner: false)
                                        .frame(width: 220)
                                }
                                // 第一屏依序發牌，後面的捲到才出現，不用再等
                                .entrance(index < 6 ? index + 2 : 0)
                                .scrollRise()
                                .transition(.movingParts.pop(Theme.gold))
                            }
                        }
                        .animation(.spring(duration: 0.4), value: list.map(\.monsterID))
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 30)
            }
            .clearNavigationBackground()
            .tabBarSafeArea()
            .navigationDestination(for: String.self) { id in
                if let monster = monsters.first(where: { $0.monsterID == id }) {
                    MonsterDetailView(monster: monster)
                        .tabBarSafeArea()
                        .navigationTransition(.zoom(sourceID: id, in: zoom))
                }
            }
            .fullScreenCover(isPresented: $showPartner) {
                PartnerView()
                    .navigationTransition(.zoom(sourceID: Self.partnerZoomID, in: zoom))
            }
            .sheet(isPresented: $showFilters) {
                DexFilterSheet(element: $elementFilter, material: $materialFilter, rarity: $rarityFilter, sort: $sort)
                    .presentationDetents([.medium])
                    .themedSheetBackground()
            }
            .sheet(item: $giftTarget) { ref in
                GiftSheet(monsterID: ref.id) {
                    giftTarget = nil
                    Task {
                        try? await Task.sleep(for: .seconds(0.6))
                        app.removeMonster(id: ref.id)
                    }
                }
                .presentationDetents([.medium, .large])
                .themedSheetBackground()
            }
            .fullScreenCover(item: $evolveTarget) { monster in
                EvolutionView(monster: monster)
            }
            .sheet(item: $shareTarget) { monster in
                ShareCardSheet(monster: monster)
                    .presentationDetents([.large])
                    .themedSheetBackground()
            }
            .onAppear {
                GiftTip.monsterCount = monsters.count
                LaunchTimer.mark("dex visible")
            }
            .onChange(of: searchFocused) { _, focused in app.isTabBarHidden = focused }
            .onDisappear { if searchFocused { app.isTabBarHidden = false } }
        }
    }

    @ViewBuilder
    private func menu(for monster: Monster) -> some View {
        Button("查看卡片", systemImage: "rectangle.portrait.on.rectangle.portrait") { path.append(monster.monsterID) }
        Button("設為今日夥伴", systemImage: "heart") { app.setPartner(monster) }
        if app.canEvolve(monster) {
            Button("進化", systemImage: "sparkles") { evolveTarget = monster }
        }
        Button("分享卡片", systemImage: "square.and.arrow.up") { shareTarget = monster }
        Button("送給好友", systemImage: "gift") {
            giftTip.invalidate(reason: .actionPerformed)
            giftTarget = MonsterRef(id: monster.monsterID)
        }
    }

    private var filterBar: some View {
        HStack(spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    FilterChip(title: String(localized: "全部"), color: nil, isOn: elementFilter == nil) {
                        elementFilter = nil
                    }
                    ForEach(Element.allCases) { element in
                        FilterChip(title: element.name, color: element.color, isOn: elementFilter == element) {
                            elementFilter = elementFilter == element ? nil : element
                        }
                    }
                }
                // 留白給選中膠囊的光暈，再用負 padding 抵銷，版面位置不變
                .padding(.vertical, 12)
                .padding(.leading, 20)
                .padding(.trailing, 18)
            }
            // 右緣淡出，不會跟篩選按鈕疊在一起
            .mask(
                HStack(spacing: 0) {
                    Color.black
                    LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                        .frame(width: 26)
                }
            )
            .padding(.vertical, -12)
            .padding(.leading, -20)

            Button {
                Haptics.tap()
                withAnimation(.spring(duration: 0.35)) {
                    isSearching.toggle()
                    if !isSearching { query = "" }
                }
                searchFocused = isSearching
            } label: {
                Image(systemName: isSearching ? "xmark" : "magnifyingglass")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(!query.isEmpty ? Theme.ink : Theme.textPrimary)
                    .frame(width: 42, height: 42)
                    .background(Circle().fill(!query.isEmpty ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(Theme.surface)))
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.15)))
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(PressableStyle(scale: 0.9))
            .accessibilityLabel(isSearching ? Text("關閉搜尋") : Text("搜尋"))

            Button {
                Haptics.tap()
                showFilters = true
            } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(materialFilter != nil || rarityFilter != nil || sort != .number ? Theme.ink : Theme.textPrimary)
                    .frame(width: 42, height: 42)
                    .background(Circle().fill(materialFilter != nil || rarityFilter != nil || sort != .number ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(Theme.surface)))
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.15)))
            }
            .buttonStyle(PressableStyle(scale: 0.9))
        }
    }
}

extension DexView {
    fileprivate var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Theme.textSecondary)
            TextField("", text: $query, prompt: Text("搜尋名字、物品或地點").foregroundStyle(Theme.textTertiary))
                .font(AppFont.ui(16))
                .foregroundStyle(Theme.textPrimary)
                .focused($searchFocused)
                .submitLabel(.search)
                .onSubmit { searchFocused = false }
                .autocorrectionDisabled()
            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.textTertiary)
                }
                .accessibilityLabel(Text("清除"))
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 46)
        .background(Capsule().fill(Theme.surface.opacity(0.9)))
        .overlay(Capsule().strokeBorder(searchFocused ? Theme.gold.opacity(0.7) : Theme.border, lineWidth: 1))
    }
}

struct MonsterRef: Identifiable, Hashable {
    let id: String
}

struct FilterChip: View {
    let title: String
    let color: Color?
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.selection()
            withAnimation(.spring(duration: 0.3)) { action() }
        } label: {
            HStack(spacing: 6) {
                if let color {
                    Circle().fill(color).frame(width: 8, height: 8).shadow(color: color.opacity(0.8), radius: 4)
                }
                Text(title)
            }
            .font(AppFont.title(15))
            .padding(.horizontal, 16)
            .frame(height: 40)
            .foregroundStyle(isOn ? Theme.ink : Theme.textPrimary)
            .background {
                if isOn {
                    Capsule().fill(Theme.goldGradient).shadow(color: Theme.gold.opacity(0.4), radius: 8, y: 2)
                } else {
                    Capsule().fill(Theme.surface.opacity(0.85))
                }
            }
            .overlay(Capsule().strokeBorder(isOn ? Theme.goldLight.opacity(0.6) : Theme.border, lineWidth: 1))
        }
        .buttonStyle(PressableStyle(scale: 0.94))
    }
}

/// 圖鑑網格裡的小卡
struct MonsterTile: View {
    let monster: Monster
    var canEvolve = false
    var isPartner = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .topLeading) {
                ElementStage(element: monster.element, intensity: 0.8)
                MonsterArtView(monster: monster, size: .tile)
                    .padding(.horizontal, 22)
                    .padding(.top, 20)
                    .padding(.bottom, 6)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                HStack {
                    RarityBadge(rarity: monster.rarity, isShiny: monster.isShiny, size: 12)
                    Spacer()
                    LevelBadge(level: monster.level)
                }
                .padding(9)
                if canEvolve {
                    Label("可進化", systemImage: "sparkles")
                        .font(AppFont.title(11))
                        .foregroundStyle(Theme.ink)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Theme.goldGradient))
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                        .padding(8)
                        .conditionalEffect(.repeat(.glow(color: Theme.gold, radius: 10), every: 2), condition: true)
                }
            }
            .frame(height: 132)
            .clipped()

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 4) {
                    Text(verbatim: monster.dexNumberText)
                        .font(.system(size: 12, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(Theme.textSecondary)
                    if isPartner {
                        Image(systemName: "heart.fill").font(.system(size: 10)).foregroundStyle(Element.fire.color)
                    }
                    if monster.evolutionStage > 0 { EvolutionStars(stage: monster.evolutionStage) }
                }
                Text(monster.name)
                    .font(AppFont.title(18))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                HStack(spacing: 5) {
                    Text(monster.material.displayName)
                    Circle().fill(Theme.textTertiary).frame(width: 3, height: 3)
                    Text(monster.element.displayName).foregroundStyle(monster.element.color)
                }
                .font(AppFont.ui(13))
                .foregroundStyle(Theme.textSecondary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 11)
        }
        .background(LinearGradient(colors: [Color(hex: 0x19214F), Color(hex: 0x121840)], startPoint: .top, endPoint: .bottom))
        .holoFoil(strength: 0.45, isActive: monster.isShiny)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        // 史詩、傳說隔一陣子掃過一道光；週期依編號錯開，才不會同時閃
        .shineSweep(monster.rarity >= .epic, cornerRadius: 20, period: 5 + Double(monster.dexNumber % 4) * 0.8, opacity: monster.rarity == .legendary ? 0.3 : 0.2)
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(LinearGradient(colors: monster.rarity.gradientColors, startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: monster.rarity >= .epic ? 2 : 1.4)
        )
        .cardShadow(cornerRadius: 20, color: monster.rarity.color.opacity(monster.rarity == .legendary ? 0.45 : 0.15), radius: monster.rarity == .legendary ? 14 : 8, y: 5)
        // 掃光和插圖比卡片寬，點擊與 VoiceOver 的範圍要跟著卡片
        .contentShape([.interaction, .accessibility], RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

struct EmptyDexView: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        VStack(spacing: 16) {
            SpiritPlaceholder(element: .light, material: .plastic, seed: "empty")
                .frame(width: 130, height: 130)
                .opacity(0.9)
            Text("圖鑑還是空的")
                .font(AppFont.title(22))
                .foregroundStyle(Theme.textPrimary)
            Text("按下方金色相機，拍下身邊的任何東西，喚醒你的第一隻物靈。")
                .font(AppFont.story(16))
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
            Button {
                app.isCapturePresented = true
            } label: {
                Label("開始捕捉", systemImage: "camera.fill")
            }
            .buttonStyle(GoldButtonStyle())
            .frame(width: 200)
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .glassCard()
    }
}

struct DexFilterSheet: View {
    @Binding var element: Element?
    @Binding var material: Material?
    @Binding var rarity: Rarity?
    @Binding var sort: DexView.DexSort
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    Text("篩選與排序").font(AppFont.title(20))
                    Spacer()
                    Button("重設") {
                        element = nil; material = nil; rarity = nil; sort = .number
                    }
                    .font(AppFont.title(15))
                    .foregroundStyle(Theme.gold)
                }
                group(String(localized: "材質")) {
                    ForEach(Material.allCases) { item in
                        FilterChip(title: item.name, color: nil, isOn: material == item) { material = material == item ? nil : item }
                    }
                }
                group(String(localized: "稀有度")) {
                    ForEach(Rarity.allCases.reversed()) { item in
                        FilterChip(title: item.name, color: item.color, isOn: rarity == item) { rarity = rarity == item ? nil : item }
                    }
                }
                group(String(localized: "排序")) {
                    ForEach(DexView.DexSort.allCases) { item in
                        Button {
                            Haptics.selection()
                            sort = item
                        } label: {
                            Text(item.title)
                                .font(AppFont.title(15))
                                .padding(.horizontal, 16)
                                .frame(height: 40)
                                .foregroundStyle(sort == item ? Theme.ink : Theme.textPrimary)
                                .background(Capsule().fill(sort == item ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(Theme.surface)))
                        }
                        .buttonStyle(PressableStyle())
                    }
                }
            }
            .padding(24)
        }
        .foregroundStyle(Theme.textPrimary)
    }

    private func group<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(AppFont.title(14)).foregroundStyle(Theme.textSecondary)
            FlowLayout(spacing: 8) { content() }
        }
    }
}
