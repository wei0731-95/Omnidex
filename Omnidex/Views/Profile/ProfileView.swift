import SwiftUI
import SwiftData
import Charts
import MapKit
import TipKit
import Pow

struct ProfileView: View {
    @Environment(AppModel.self) private var app
    @Query(sort: \Monster.dexNumber) private var monsters: [Monster]
    @Query(sort: \Friend.name) private var friends: [Friend]
    @State private var path: [String] = []
    @State private var showMap = false
    @State private var copied = 0
    @State private var showAchievements = false
    @State private var showCollection = false

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    ScreenHeader(eyebrow: "TRAINER", title: String(localized: "我的")) { EmptyView() }
                    trainerCard
                        .entrance(0)
                    dailyRow
                        .entrance(1)
                    statTiles
                        .entrance(2)
                    progressSection
                        .entrance(3)
                    chartsSection
                    mapCard
                    FriendsSection(path: $path)
                    SettingsSection()
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 30)
            }
            .clearNavigationBackground()
            .tabBarSafeArea()
            .navigationDestination(for: String.self) { uid in
                FriendDexView(uid: uid)
                    .tabBarSafeArea()
            }
            .fullScreenCover(isPresented: $showMap) {
                CaptureMapView()
            }
            .navigationDestination(isPresented: $showAchievements) {
                AchievementsView().tabBarSafeArea()
            }
            .navigationDestination(isPresented: $showCollection) {
                CollectionGridView().tabBarSafeArea()
            }
        }
    }

    // MARK: 訓練家卡

    private var trainerCard: some View {
        let level = app.trainerLevel
        let progress = Progression.trainerProgress(exp: app.trainer.exp)
        return VStack(spacing: 16) {
            HStack(spacing: 16) {
                ZStack {
                    Circle()
                        .stroke(Color.white.opacity(0.1), lineWidth: 5)
                        .frame(width: 86, height: 86)
                    GrowingProgress(value: progress, delay: 0.25) { shown in
                        Circle()
                            .trim(from: 0, to: max(0, min(1, shown)))
                            .stroke(Theme.goldGradient, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                            .shadow(color: Theme.gold.opacity(0.6), radius: 5)
                    }
                    .frame(width: 86, height: 86)
                    InitialAvatar(text: app.trainer.name.isEmpty ? "?" : app.trainer.name, color: Theme.gold, size: 70, imageName: InitialAvatar.trainerImage(for: app.cloud.uid))
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text(app.trainer.name.isEmpty ? String(localized: "訓練家") : app.trainer.name)
                        .font(AppFont.display(26))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                    HStack(spacing: 8) {
                        Text(verbatim: "Lv \(level)")
                            .font(AppFont.number(14))
                            .foregroundStyle(Theme.ink)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Theme.goldGradient))
                        Text("訓練家").font(AppFont.ui(14)).foregroundStyle(Theme.textSecondary)
                    }
                    Text("距離下一級 \(Int(((1 - progress) * 100).rounded()))%")
                        .font(AppFont.ui(12))
                        .foregroundStyle(Theme.textTertiary)
                }
                Spacer(minLength: 0)
            }

            if !app.trainer.friendCode.isEmpty {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("好友碼").font(AppFont.ui(12)).foregroundStyle(Theme.textSecondary)
                        Text(verbatim: app.trainer.friendCode)
                            .font(.system(size: 22, weight: .heavy, design: .monospaced))
                            .foregroundStyle(Theme.goldGradient)
                            .tracking(2)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                    }
                    Spacer()
                    Button {
                        UIPasteboard.general.string = app.trainer.friendCode
                        copied += 1
                        Haptics.success()
                    } label: {
                        Label("複製", systemImage: "doc.on.doc")
                    }
                    .buttonStyle(PillButtonStyle())
                    .changeEffect(.rise(origin: UnitPoint(x: 0.5, y: 0)) {
                        Text("已複製").font(AppFont.title(13)).foregroundStyle(Theme.success)
                    }, value: copied)
                    ShareLink(item: String(localized: "一起來玩萬物圖鑑！我的好友碼是 \(app.trainer.friendCode)")) {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(Theme.gold)
                            .frame(width: 38, height: 38)
                            .background(Circle().strokeBorder(Theme.gold.opacity(0.85), lineWidth: 1.5))
                    }
                }
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.black.opacity(0.22)))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.gold.opacity(0.3), style: StrokeStyle(lineWidth: 1, dash: [5, 4])))
            }
        }
        .padding(18)
        .background(alignment: .topTrailing) {
            // 右上角淡淡的魔法陣，讓名片不會太素
            MagicCircle(color: Theme.gold.opacity(0.6), speed: 0.15)
                .frame(width: 210, height: 210)
                .offset(x: 56, y: -50)
                .opacity(0.3)
                .allowsHitTesting(false)
        }
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .glassCard(border: [Theme.gold.opacity(0.6), Theme.border.opacity(0.4), Theme.gold.opacity(0.25)])
        .shineSweep(cornerRadius: 24, period: 7, opacity: 0.16)
    }

    // MARK: 簽到與糖果

    private var dailyRow: some View {
        let status = app.checkInStatus
        return HStack(spacing: 12) {
            Button {
                Haptics.tap()
                app.isCheckInPresented = true
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: status.canClaim ? "gift.fill" : "calendar.badge.checkmark")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(status.canClaim ? AnyShapeStyle(Theme.ink) : AnyShapeStyle(Theme.gold))
                        .frame(width: 38, height: 38)
                        .background(Circle().fill(status.canClaim ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(Theme.gold.opacity(0.15))))
                    VStack(alignment: .leading, spacing: 1) {
                        Text("每日簽到").font(AppFont.title(15)).foregroundStyle(Theme.textPrimary)
                        Group {
                            if status.canClaim {
                                Text("今天的獎勵還沒領")
                            } else {
                                Text("連續 \(status.streakAfterClaim) 天")
                            }
                        }
                        .font(AppFont.ui(12))
                        .foregroundStyle(status.canClaim ? Theme.gold : Theme.textSecondary)
                    }
                    Spacer(minLength: 0)
                }
                .padding(12)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .glassCard(cornerRadius: 18, border: status.canClaim ? [Theme.gold.opacity(0.8), Theme.border.opacity(0.4)] : nil)
                .shineSweep(status.canClaim, cornerRadius: 18, period: 3.5, opacity: 0.3)
            }
            .buttonStyle(PressableStyle(scale: 0.97))

            HStack(spacing: 8) {
                CandyIcon(size: 22)
                VStack(alignment: .leading, spacing: 1) {
                    CountUp(value: app.trainer.candies, delay: 0.1)
                        .font(AppFont.number(20))
                        .foregroundStyle(Theme.textPrimary)
                    Text("經驗糖果").font(AppFont.ui(11)).foregroundStyle(Theme.textSecondary)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxHeight: .infinity)
            .glassCard(cornerRadius: 18)
            .accessibilityElement(children: .combine)
        }
        // 文字較長的語言會多一行，兩張卡仍然一樣高
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: 成就與收集格

    private var progressSection: some View {
        let unlocked = Achievement.allCases.filter { app.isUnlocked($0) }
        let recent = unlocked.sorted { (app.trainer.achievements[$0.rawValue] ?? .distantPast) > (app.trainer.achievements[$1.rawValue] ?? .distantPast) }
        let cells = Set(monsters.map { $0.elementRaw + "|" + $0.materialRaw })
        let total = Element.allCases.count * Material.allCases.count
        return HStack(spacing: 12) {
            Button {
                Haptics.tap()
                showAchievements = true
            } label: {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("成就").font(AppFont.title(16)).foregroundStyle(Theme.textPrimary)
                            .lineLimit(1).minimumScaleFactor(0.7)
                        Spacer()
                        Text(verbatim: "\(unlocked.count)/\(Achievement.allCases.count)")
                            .font(AppFont.number(13))
                            .foregroundStyle(Theme.gold)
                    }
                    HStack(spacing: -8) {
                        if recent.isEmpty {
                            ForEach([Achievement.firstCapture, .firstWin, .checkIn7], id: \.self) { achievement in
                                AchievementMedal(achievement: achievement, unlocked: false, size: 40)
                            }
                        } else {
                            ForEach(recent.prefix(4), id: \.self) { achievement in
                                AchievementMedal(achievement: achievement, unlocked: true, size: 40)
                            }
                        }
                    }
                    .frame(height: 44)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .glassCard(cornerRadius: 20)
            }
            .buttonStyle(PressableStyle(scale: 0.97))

            Button {
                Haptics.tap()
                showCollection = true
            } label: {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("收集格").font(AppFont.title(16)).foregroundStyle(Theme.textPrimary)
                            .lineLimit(1).minimumScaleFactor(0.7)
                        Spacer()
                        Text(verbatim: "\(cells.count)/\(total)")
                            .font(AppFont.number(13))
                            .foregroundStyle(Theme.gold)
                    }
                    MiniCollectionGrid(cells: cells)
                        .frame(height: 44)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .glassCard(cornerRadius: 20)
            }
            .buttonStyle(PressableStyle(scale: 0.97))
        }
    }

    private var statTiles: some View {
        HStack(spacing: 12) {
            StatTile(value: monsters.count, label: String(localized: "已收集"), icon: "books.vertical.fill", tint: Theme.gold)
            StatTile(value: app.trainer.wins, label: String(localized: "勝場"), icon: "trophy.fill", tint: Element.thunder.color)
            StatTile(value: app.captureStreak(), label: String(localized: "連續天數"), icon: "flame.fill", tint: Element.fire.color)
        }
    }

    // MARK: 圖表

    private var chartsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: String(localized: "圖鑑分析"))
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("屬性分布").font(AppFont.title(14)).foregroundStyle(Theme.textSecondary)
                    GrowingProgress(value: 1, whenVisible: true) { shown in
                        ElementRadar(counts: Dictionary(grouping: monsters, by: \.element).mapValues(\.count), growth: shown)
                    }
                    .frame(height: 150)
                }
                .padding(14)
                .frame(maxWidth: .infinity)
                .glassCard(cornerRadius: 20)

                VStack(alignment: .leading, spacing: 8) {
                    Text("稀有度").font(AppFont.title(14)).foregroundStyle(Theme.textSecondary)
                    GrowingProgress(value: 1, delay: 0.1, whenVisible: true) { shown in
                        RarityDonut(counts: Dictionary(grouping: monsters, by: \.rarity).mapValues(\.count))
                            // 像畫圓一樣順時針露出來
                            .mask {
                                Circle()
                                    .trim(from: 0, to: max(0.001, min(1, shown)))
                                    .stroke(style: StrokeStyle(lineWidth: 160))
                                    .rotationEffect(.degrees(-90))
                            }
                    }
                    .frame(height: 150)
                }
                .padding(14)
                .frame(maxWidth: .infinity)
                .glassCard(cornerRadius: 20)
            }
            GrowingProgress(value: 1, whenVisible: true) { shown in
                WeeklyCaptureChart(dates: monsters.filter { $0.receivedFrom == nil }.map(\.capturedAt), growth: shown)
            }
                .padding(14)
                .glassCard(cornerRadius: 20)
        }
    }

    // MARK: 地圖

    private var mapCard: some View {
        let located = monsters.filter { $0.latitude != nil && $0.longitude != nil }
        return VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: String(localized: "捕獲地圖")) {
                Text("\(located.count) 個地點").font(AppFont.ui(12)).foregroundStyle(Theme.textSecondary)
            }
            Button {
                showMap = true
            } label: {
                ZStack(alignment: .bottomTrailing) {
                    CaptureMap(monsters: located, interactive: false)
                        .frame(height: 190)
                        .allowsHitTesting(false)
                    Label("展開", systemImage: "arrow.up.left.and.arrow.down.right")
                        .font(AppFont.title(12))
                        .foregroundStyle(Theme.ink)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(Theme.goldGradient))
                        .padding(10)
                }
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Theme.border, lineWidth: 1))
            }
            .buttonStyle(PressableStyle(scale: 0.98))
        }
    }
}

// MARK: - 小元件

/// 「我的」頁上的收集格縮圖：6×8 個小點
private struct MiniCollectionGrid: View {
    let cells: Set<String>

    var body: some View {
        Grid(horizontalSpacing: 3, verticalSpacing: 3) {
            ForEach(Element.allCases) { element in
                GridRow {
                    ForEach(Material.allCases) { material in
                        let lit = cells.contains(element.rawValue + "|" + material.rawValue)
                        RoundedRectangle(cornerRadius: 1.5)
                            .fill(lit ? element.color : Color.white.opacity(0.08))
                            .shadow(color: lit ? element.color.opacity(0.6) : .clear, radius: 2)
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }
}

private struct StatTile: View {
    var value: Int
    var label: String
    var icon: String
    var tint: Color

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 34, height: 34)
                .background(Circle().fill(tint.opacity(0.15)))
            CountUp(value: value, delay: 0.2)
                .font(AppFont.number(24))
                .foregroundStyle(Theme.textPrimary)
            Text(label).font(AppFont.ui(12)).foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .glassCard(cornerRadius: 18)
    }
}

/// 六屬性雷達圖
struct ElementRadar: View, Animatable {
    var counts: [Element: Int]
    /// 0…1，從中心往外長
    var growth: Double = 1

    var animatableData: Double {
        get { growth }
        set { growth = newValue }
    }

    var body: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let radius = min(size.width, size.height) / 2 - 18
            let elements = Element.allCases
            let maxValue = max(1, counts.values.max() ?? 1)
            func point(_ index: Int, _ r: CGFloat) -> CGPoint {
                let angle = -Double.pi / 2 + Double(index) / Double(elements.count) * .pi * 2
                return CGPoint(x: center.x + cos(angle) * r, y: center.y + sin(angle) * r)
            }
            // 格線
            for level in 1...3 {
                var grid = Path()
                for i in elements.indices {
                    let p = point(i, radius * CGFloat(level) / 3)
                    if i == 0 { grid.move(to: p) } else { grid.addLine(to: p) }
                }
                grid.closeSubpath()
                context.stroke(grid, with: .color(.white.opacity(0.1)), lineWidth: 1)
            }
            for i in elements.indices {
                var axis = Path()
                axis.move(to: center)
                axis.addLine(to: point(i, radius))
                context.stroke(axis, with: .color(.white.opacity(0.08)), lineWidth: 1)
            }
            // 數值
            var shape = Path()
            for (i, element) in elements.enumerated() {
                let value = CGFloat(counts[element] ?? 0) / CGFloat(maxValue)
                let p = point(i, radius * max(0.06, value) * growth)
                if i == 0 { shape.move(to: p) } else { shape.addLine(to: p) }
            }
            shape.closeSubpath()
            context.fill(shape, with: .linearGradient(Gradient(colors: [Theme.goldLight.opacity(0.55), Theme.gold.opacity(0.25)]), startPoint: CGPoint(x: center.x, y: 0), endPoint: CGPoint(x: center.x, y: size.height)))
            context.stroke(shape, with: .color(Theme.gold), lineWidth: 1.5)
            // 標籤
            for (i, element) in elements.enumerated() {
                let p = point(i, radius + 11)
                context.draw(Text(Image(systemName: element.symbol)).font(.system(size: 11, weight: .bold)).foregroundStyle(element.color), at: p)
            }
        }
    }
}

/// 稀有度甜甜圈（Swift Charts）
struct RarityDonut: View {
    var counts: [Rarity: Int]

    var body: some View {
        let total = counts.values.reduce(0, +)
        ZStack {
            Chart(Rarity.allCases) { rarity in
                SectorMark(
                    angle: .value("數量", total == 0 ? 1 : counts[rarity] ?? 0),
                    innerRadius: .ratio(0.62),
                    angularInset: 2
                )
                .cornerRadius(4)
                .foregroundStyle(total == 0 ? Color.white.opacity(0.08) : rarity == .common ? rarity.color.opacity(0.45) : rarity.color)
            }
            .chartLegend(.hidden)
            VStack(spacing: 0) {
                Text(verbatim: "\(counts[.legendary] ?? 0)")
                    .font(AppFont.number(22))
                    .foregroundStyle(Rarity.legendary.color)
                Text("傳說").font(AppFont.ui(11)).foregroundStyle(Theme.textSecondary)
            }
        }
    }
}

/// 近 7 天捕捉數（Swift Charts）
struct WeeklyCaptureChart: View {
    var dates: [Date]
    /// 0…1，長條從底部長起來
    var growth: Double = 1

    private struct Day: Identifiable {
        var date: Date
        var count: Int
        var id: Date { date }
    }

    private var days: [Day] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        return (0..<7).reversed().map { offset in
            let day = calendar.date(byAdding: .day, value: -offset, to: today) ?? today
            let count = dates.filter { calendar.isDate($0, inSameDayAs: day) }.count
            return Day(date: day, count: count)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("近 7 天捕捉").font(AppFont.title(14)).foregroundStyle(Theme.textSecondary)
                Spacer()
                Text("共 \(days.reduce(0) { $0 + $1.count }) 隻").font(AppFont.ui(12)).foregroundStyle(Theme.textTertiary)
            }
            Chart(days) { day in
                BarMark(
                    x: .value("日期", day.date, unit: .day),
                    y: .value("捕捉", Double(day.count) * growth),
                    width: .ratio(0.55)
                )
                .cornerRadius(6)
                .foregroundStyle(Calendar.current.isDateInToday(day.date) ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(Theme.gold.opacity(0.35)))
                .annotation(position: .top, spacing: 3) {
                    if day.count > 0 {
                        Text(verbatim: "\(day.count)").font(AppFont.number(10, weight: .bold)).foregroundStyle(Theme.textSecondary)
                    }
                }
            }
            .chartYScale(domain: 0...(Double(max(1, days.map(\.count).max() ?? 1)) * 1.2))
            .chartYAxis(.hidden)
            .chartXAxis {
                AxisMarks(values: .stride(by: .day)) { _ in
                    AxisValueLabel(format: .dateTime.weekday(.narrow))
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            .frame(height: 110)
        }
    }
}

// MARK: - 地圖

struct CaptureMap: View {
    var monsters: [Monster]
    var interactive: Bool
    @State private var position: MapCameraPosition = .automatic
    @State private var selected: String?

    var body: some View {
        Map(position: $position, interactionModes: interactive ? .all : []) {
            ForEach(monsters) { monster in
                if let lat = monster.latitude, let lon = monster.longitude {
                    Annotation(monster.name, coordinate: CLLocationCoordinate2D(latitude: lat, longitude: lon)) {
                        MapPin(monster: monster, isSelected: selected == monster.monsterID)
                            .onTapGesture {
                                withAnimation(.spring(duration: 0.3)) {
                                    selected = selected == monster.monsterID ? nil : monster.monsterID
                                }
                            }
                    }
                    .annotationTitles(interactive ? .automatic : .hidden)
                }
            }
        }
        .mapStyle(.standard(elevation: .realistic, pointsOfInterest: .excludingAll))
        .environment(\.colorScheme, .dark)
        .overlay {
            if monsters.isEmpty {
                ZStack {
                    Theme.bgTop.opacity(0.6)
                    Text("捕捉時開啟定位，就會在這裡留下足跡")
                        .font(AppFont.ui(13))
                        .foregroundStyle(Theme.textSecondary)
                }
            }
        }
    }
}

private struct MapPin: View {
    let monster: Monster
    var isSelected: Bool

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Circle()
                    .fill(LinearGradient(colors: [monster.element.color, monster.element.deepColor], startPoint: .top, endPoint: .bottom))
                MonsterArtView(monster: monster).padding(5)
            }
            .frame(width: isSelected ? 58 : 40, height: isSelected ? 58 : 40)
            .overlay(Circle().strokeBorder(LinearGradient(colors: monster.rarity.gradientColors, startPoint: .top, endPoint: .bottom), lineWidth: 2.5))
            .shadow(color: monster.element.color.opacity(0.7), radius: 6)
            Triangle()
                .fill(monster.rarity.color)
                .frame(width: 10, height: 7)
                .rotationEffect(.degrees(180))
        }
    }
}

struct CaptureMapView: View {
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Monster.dexNumber) private var monsters: [Monster]

    var body: some View {
        ZStack(alignment: .topLeading) {
            CaptureMap(monsters: monsters.filter { $0.latitude != nil }, interactive: true)
                .ignoresSafeArea()
            HStack {
                CircleIconButton(systemName: "xmark", size: 42) { dismiss() }
                Spacer()
                Text("捕獲地圖")
                    .font(AppFont.title(17))
                    .foregroundStyle(Theme.textPrimary)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 9)
                    .background(Capsule().fill(.ultraThinMaterial))
                Spacer()
                Color.clear.frame(width: 42, height: 42)
            }
            .padding(.horizontal, 16)
        }
    }
}

// MARK: - 好友

private struct FriendsSection: View {
    @Binding var path: [String]
    @Environment(AppModel.self) private var app
    @Query(sort: \Friend.name) private var friends: [Friend]
    @State private var code = ""
    @State private var isAdding = false
    @State private var error: String?
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: String(localized: "好友")) {
                Text(verbatim: "\(friends.count)").font(AppFont.number(14)).foregroundStyle(Theme.textSecondary)
            }
            if app.cloud.isSignedIn {
                HStack(spacing: 10) {
                    TextField("輸入好友碼，例如 OMNI-1234", text: $code)
                        .font(AppFont.ui(15))
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .focused($focused)
                        .padding(.horizontal, 14)
                        .frame(height: 44)
                        .background(Capsule().fill(Theme.surface.opacity(0.95)))
                        .overlay(Capsule().strokeBorder(focused ? Theme.gold.opacity(0.6) : Theme.border))
                        .onChange(of: focused) { _, value in app.isTabBarHidden = value }
                    Button {
                        add()
                    } label: {
                        if isAdding { ProgressView().tint(Theme.ink) } else { Text("加入") }
                    }
                    .buttonStyle(PillButtonStyle(filled: true))
                    .disabled(code.count < 4 || isAdding)
                }
                if let error {
                    Text(error).font(AppFont.ui(13)).foregroundStyle(Theme.danger)
                }
                ForEach(friends) { friend in
                    Button {
                        path.append(friend.uid)
                    } label: {
                        HStack(spacing: 12) {
                            InitialAvatar(text: friend.name, color: .avatar(for: friend.uid), size: 44, imageName: InitialAvatar.trainerImage(for: friend.uid))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(friend.name).font(AppFont.title(16)).foregroundStyle(Theme.textPrimary)
                                Text("Lv \(friend.level) · 勝場 \(friend.wins)")
                                    .font(AppFont.ui(12))
                                    .foregroundStyle(Theme.textSecondary)
                            }
                            Spacer()
                            Text("看圖鑑").font(AppFont.title(13)).foregroundStyle(Theme.gold)
                            Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(Theme.textTertiary)
                        }
                        .padding(12)
                        .glassCard(cornerRadius: 18)
                    }
                    .buttonStyle(PressableStyle(scale: 0.98))
                    .contextMenu {
                        Button("移除好友", systemImage: "person.badge.minus", role: .destructive) {
                            Task {
                                await app.cloud.removeFriend(uid: friend.uid)
                                await app.loadFriends()
                            }
                        }
                    }
                }
            } else {
                HStack(spacing: 12) {
                    Image(systemName: "icloud.slash").font(.system(size: 20)).foregroundStyle(Theme.gold)
                    Text("離線模式沒有好友功能。到下方「帳號」登入，就能加好友、送卡、非同步對戰。")
                        .font(AppFont.ui(14))
                        .foregroundStyle(Theme.textSecondary)
                    Spacer(minLength: 0)
                }
                .padding(14)
                .glassCard(cornerRadius: 18)
            }
        }
        .onChange(of: app.pendingFriendCode, initial: true) { _, pending in
            guard let pending, app.cloud.isSignedIn else { return }
            code = pending
            error = nil
            app.pendingFriendCode = nil
        }
    }

    private func add() {
        let trimmed = code.trimmingCharacters(in: .whitespaces).uppercased()
        guard trimmed != app.trainer.friendCode else {
            error = String(localized: "這是你自己的好友碼喔！")
            return
        }
        isAdding = true
        error = nil
        focused = false
        Task {
            do {
                let trainer = try await app.addFriend(code: trimmed)
                code = ""
                Haptics.success()
                app.showToast(icon: "person.fill.badge.plus", title: String(localized: "成為好友了！"), message: trainer.name, tint: Theme.success)
            } catch {
                self.error = CloudService.message(for: error)
                Haptics.error()
            }
            isAdding = false
        }
    }
}

/// 看好友的圖鑑（從 Firestore 讀）
struct FriendDexView: View {
    let uid: String
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var monsters: [MonsterSnapshot] = []
    @State private var isLoading = true
    @State private var errorText: String?
    @State private var selected: MonsterSnapshot?

    private var trainer: RemoteTrainer? { app.remoteFriends[uid] }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 14) {
                    InitialAvatar(text: trainer?.name ?? "?", color: .avatar(for: uid), size: 60, imageName: InitialAvatar.trainerImage(for: uid))
                    VStack(alignment: .leading, spacing: 4) {
                        Text(trainer?.name ?? "").font(AppFont.display(24)).foregroundStyle(Theme.textPrimary)
                        Text("Lv \(trainer?.level ?? 1) · \(trainer?.wins ?? 0) 勝 \(trainer?.losses ?? 0) 敗")
                            .font(AppFont.ui(13))
                            .foregroundStyle(Theme.textSecondary)
                    }
                    Spacer()
                    VStack(spacing: 0) {
                        Text(verbatim: "\(monsters.count)").font(AppFont.number(26)).foregroundStyle(Theme.goldGradient)
                        Text("已收集").font(AppFont.ui(11)).foregroundStyle(Theme.textSecondary)
                    }
                }
                .padding(16)
                .glassCard()

                if isLoading {
                    ProgressView().tint(Theme.gold).frame(maxWidth: .infinity).padding(40)
                } else if let errorText {
                    Text(errorText).font(AppFont.ui(14)).foregroundStyle(Theme.danger)
                } else if monsters.isEmpty {
                    Text("對方的圖鑑還是空的").font(AppFont.ui(14)).foregroundStyle(Theme.textSecondary).frame(maxWidth: .infinity).padding(40)
                } else {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                        ForEach(monsters) { snapshot in
                            SnapshotTile(snapshot: snapshot)
                                .onTapGesture { selected = snapshot }
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 30)
        }
        .clearNavigationBackground()
        .navigationBarBackButtonHidden()
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button { dismiss() } label: {
                    Image(systemName: "chevron.left").font(.system(size: 16, weight: .bold)).foregroundStyle(Theme.textPrimary)
                }
            }
            ToolbarItem(placement: .principal) {
                Text("好友的圖鑑").font(AppFont.title(17)).foregroundStyle(Theme.textPrimary)
            }
        }
        .sheet(item: $selected) { snapshot in
            SnapshotDetailSheet(snapshot: snapshot)
                .presentationDetents([.medium])
                .themedSheetBackground()
        }
        .task {
            do {
                monsters = try await app.cloud.fetchMonsters(of: uid).sorted { $0.dexNumber < $1.dexNumber }
            } catch {
                errorText = CloudService.message(for: error)
            }
            isLoading = false
        }
    }
}

struct SnapshotTile: View {
    let snapshot: MonsterSnapshot

    var body: some View {
        VStack(spacing: 4) {
            ZStack(alignment: .topLeading) {
                ElementStage(element: snapshot.element, intensity: 0.7)
                MonsterArtView(snapshot: snapshot).padding(10)
                RarityBadge(rarity: snapshot.rarity, isShiny: snapshot.isShiny, size: 9).padding(5)
            }
            .frame(height: 92)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(LinearGradient(colors: snapshot.rarity.gradientColors, startPoint: .top, endPoint: .bottom), lineWidth: 1.2))
            Text(snapshot.name).font(AppFont.title(13)).foregroundStyle(Theme.textPrimary).lineLimit(1).minimumScaleFactor(0.7)
            Text(verbatim: "Lv \(snapshot.level)").font(AppFont.number(10, weight: .semibold)).foregroundStyle(Theme.textSecondary)
        }
    }
}

private struct SnapshotDetailSheet: View {
    let snapshot: MonsterSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                ZStack {
                    ElementStage(element: snapshot.element, intensity: 0.8)
                    MonsterArtView(snapshot: snapshot, floating: true).padding(12)
                }
                .frame(width: 110, height: 110)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                VStack(alignment: .leading, spacing: 6) {
                    RarityBadge(rarity: snapshot.rarity, isShiny: snapshot.isShiny)
                    Text(snapshot.name).font(AppFont.display(24)).foregroundStyle(Theme.textPrimary)
                    Text(verbatim: "\(snapshot.species) · Lv \(snapshot.level)").font(AppFont.ui(13)).foregroundStyle(Theme.textSecondary)
                    HStack(spacing: 6) {
                        ElementChip(element: snapshot.element, compact: true)
                        MaterialChip(material: snapshot.material, compact: true)
                    }
                }
            }
            Text(snapshot.dexDescription)
                .font(AppFont.story(16))
                .foregroundStyle(Theme.textSecondary)
            StatBars(stats: snapshot.stats, tint: snapshot.element.color)
        }
        .padding(22)
    }
}

// MARK: - 設定

private struct SettingsSection: View {
    @Environment(AppModel.self) private var app
    @Environment(\.modelContext) private var context
    @AppStorage("soundEnabled") private var soundEnabled = true
    @AppStorage("hapticsEnabled") private var hapticsEnabled = true
    @State private var confirmSignOut = false
    @State private var confirmClear = false
    @State private var showCredits = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: String(localized: "設定"))
            VStack(spacing: 0) {
                row(icon: "globe", tint: Element.water.color, title: String(localized: "語言")) {
                    Button {
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    } label: {
                        HStack(spacing: 4) {
                            Text(Locale.current.localizedString(forLanguageCode: Locale.current.language.languageCode?.identifier ?? "zh") ?? "")
                            Image(systemName: "arrow.up.forward.square")
                        }
                        .font(AppFont.ui(14))
                        .foregroundStyle(Theme.textSecondary)
                    }
                }
                divider
                row(icon: "speaker.wave.2.fill", tint: Element.wind.color, title: String(localized: "音效")) {
                    Toggle("", isOn: $soundEnabled).labelsHidden().tint(Theme.gold)
                }
                divider
                row(icon: "iphone.radiowaves.left.and.right", tint: Element.dark.color, title: String(localized: "觸覺回饋")) {
                    Toggle("", isOn: $hapticsEnabled).labelsHidden().tint(Theme.gold)
                }
                divider
                powerSavingRow
                divider
                row(icon: "lightbulb.fill", tint: Element.thunder.color, title: String(localized: "重新顯示提示")) {
                    Button("重設") {
                        UserDefaults.standard.set(true, forKey: "resetTipsOnLaunch")
                        app.showToast(icon: "lightbulb.fill", title: String(localized: "提示已重設"), message: String(localized: "下次開啟 App 時會再次出現"))
                    }
                    .font(AppFont.title(14))
                    .foregroundStyle(Theme.gold)
                }
            }
            .glassCard(cornerRadius: 20)

            SectionTitle(title: String(localized: "顯卡插圖"))
            GPUArtSettings()

            SectionTitle(title: String(localized: "示範資料"))
            VStack(alignment: .leading, spacing: 12) {
                Text("載入 8 隻插畫物靈、對戰紀錄與台北的捕獲地點，方便展示所有功能。清除時只會刪掉示範資料。")
                    .font(AppFont.ui(13))
                    .foregroundStyle(Theme.textSecondary)
                HStack(spacing: 10) {
                    Button {
                        GameContent.loadDemo(into: context, app: app)
                        Haptics.success()
                        SoundFX.shared.play(.rareReveal)
                        app.showToast(icon: "sparkles", title: String(localized: "示範資料已載入"), message: String(localized: "到圖鑑看看吧！"))
                    } label: {
                        Label("一鍵載入", systemImage: "square.and.arrow.down.on.square")
                    }
                    .buttonStyle(GoldButtonStyle(height: 46))
                    Button {
                        confirmClear = true
                    } label: {
                        Label("清除", systemImage: "trash")
                    }
                    .buttonStyle(GhostButtonStyle(height: 46, tint: Theme.danger))
                    .confirmationDialog("清除示範資料？", isPresented: $confirmClear, titleVisibility: .visible) {
                        Button("清除", role: .destructive) {
                            GameContent.clearDemo(from: context, app: app)
                            app.showToast(icon: "trash", title: String(localized: "示範資料已清除"))
                        }
                        Button("取消", role: .cancel) {}
                    } message: {
                        Text("只會刪掉示範用的物靈和戰報，你自己捕捉的不受影響。")
                    }
                }
            }
            .padding(16)
            .glassCard(cornerRadius: 20)

            SectionTitle(title: String(localized: "帳號"))
            VStack(spacing: 0) {
                row(icon: app.cloud.isSignedIn ? "person.crop.circle.badge.checkmark" : "icloud.slash", tint: Theme.gold,
                    title: app.cloud.email ?? String(localized: "離線模式")) {
                    EmptyView()
                }
                divider
                Button {
                    confirmSignOut = true
                } label: {
                    HStack {
                        Text(app.cloud.isSignedIn ? "登出" : "離開離線模式並登入")
                            .font(AppFont.title(15))
                            .foregroundStyle(app.cloud.isSignedIn ? Theme.danger : Theme.gold)
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    .frame(height: 52)
                }
                .confirmationDialog(app.cloud.isSignedIn ? "確定要登出嗎？" : "要離開離線模式嗎？", isPresented: $confirmSignOut, titleVisibility: .visible) {
                    Button(app.cloud.isSignedIn ? "登出" : "前往登入", role: .destructive) { app.signOut() }
                    Button("取消", role: .cancel) {}
                } message: {
                    Text(app.cloud.isSignedIn ? "物靈已同步到雲端，下次登入會自動還原。" : "離線資料會保留在這台裝置上。")
                }
            }
            .glassCard(cornerRadius: 20)

            Button {
                showCredits = true
            } label: {
                HStack {
                    Text("關於萬物圖鑑・授權").font(AppFont.ui(14)).foregroundStyle(Theme.textSecondary)
                    Spacer()
                    Text(verbatim: "v\(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0")")
                        .font(AppFont.number(12, weight: .semibold))
                        .foregroundStyle(Theme.textTertiary)
                }
                .padding(.horizontal, 6)
            }
        }
        .sheet(isPresented: $showCredits) {
            CreditsView()
                .themedSheetBackground()
        }
    }

    private var divider: some View {
        Rectangle().fill(Color.white.opacity(0.06)).frame(height: 1).padding(.leading, 58)
    }

    private var powerSavingRow: some View {
        @Bindable var effects = EffectsMode.shared
        return VStack(alignment: .leading, spacing: 0) {
            row(icon: "leaf.fill", tint: Theme.success, title: String(localized: "省電模式")) {
                Toggle("", isOn: $effects.userEnabled).labelsHidden().tint(Theme.gold)
            }
            Group {
                if effects.lowPower && !effects.userEnabled {
                    Text("手機正在低電量模式，已自動減少特效。")
                } else {
                    Text("關掉背景光點、卡片箔光與漂浮動畫，舊手機更順、更省電。")
                }
            }
            .font(AppFont.ui(12))
            .foregroundStyle(Theme.textTertiary)
            .padding(.leading, 58)
            .padding(.trailing, 16)
            .padding(.top, -8)
            .padding(.bottom, 12)
        }
    }

    private func row<Trailing: View>(icon: String, tint: Color, title: String, @ViewBuilder trailing: () -> Trailing) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 30, height: 30)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(tint.opacity(0.15)))
            Text(title).font(AppFont.title(15)).foregroundStyle(Theme.textPrimary).lineLimit(1)
            Spacer()
            trailing()
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 52)
    }
}

private struct CreditsView: View {
    @Environment(\.dismiss) private var dismiss

    private let credits: [(String, String)] = [
        ("源泉圓體 GenSenRounded", "SIL Open Font License 1.1 · ButTaiwan"),
        ("霞鶩文楷 LXGW WenKai TC", "SIL Open Font License 1.1 · LXGW"),
        ("jf 粉圓 Huninn", "SIL Open Font License 1.1 · justfont"),
        ("Firebase", "Apache License 2.0 · Google"),
        ("Pow", "MIT · Emerge Tools"),
        ("Vortex", "MIT · Paul Hudson"),
        ("Inferno", "MIT · Paul Hudson"),
        ("Glur", "MIT · João Gabriel"),
        ("ConfettiSwiftUI", "MIT · Simon Bachmann"),
        ("Lottie", "Apache License 2.0 · Airbnb"),
        ("天氣資料 Open-Meteo", "CC BY 4.0 · open-meteo.com"),
    ]

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("萬物圖鑑 Omnidex").font(AppFont.display(22))
                        Text("萬物皆有靈。拍下身邊的東西，喚醒屬於你的物靈。")
                            .font(AppFont.story(15))
                            .foregroundStyle(Theme.textSecondary)
                    }
                    .padding(.vertical, 6)
                }
                Section("字體與套件") {
                    ForEach(credits, id: \.0) { item in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.0).font(AppFont.title(15))
                            Text(item.1).font(AppFont.ui(12)).foregroundStyle(Theme.textSecondary)
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }.foregroundStyle(Theme.gold)
                }
            }
        }
    }
}
