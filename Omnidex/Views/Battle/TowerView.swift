import SwiftUI
import SwiftData
import Pow

/// 挑戰塔：50 層，每 5 層一隻守關者。只能挑戰下一層，通過才往上。
struct TowerView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Query private var monsters: [Monster]
    @State private var setup: BattleSetup?

    var body: some View {
        let next = app.nextTowerFloor
        ZStack {
            if UIImage(named: "bg_tower") != nil {
                SceneBackdrop(imageName: "bg_tower", dim: 0.3)
                    .ignoresSafeArea()
            } else {
                StarfieldBackground(accent: Element.dark.color)
            }

            VStack(spacing: 0) {
                header
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            TowerTop()
                            ForEach((1...Tower.maxFloor).reversed(), id: \.self) { floor in
                                FloorRow(floor: floor, state: state(of: floor))
                                    .id(floor)
                            }
                            TowerBase()
                        }
                        .padding(.horizontal, 28)
                        .padding(.top, 10)
                        .padding(.bottom, 24)
                    }
                    .scrollIndicators(.hidden)
                    .onAppear { proxy.scrollTo(next, anchor: .center) }
                    .onChange(of: app.trainer.towerBest) { _, _ in
                        withAnimation(.smooth(duration: 0.8)) { proxy.scrollTo(app.nextTowerFloor, anchor: .center) }
                    }
                }
                challengePanel(floor: next)
            }
        }
        .fullScreenCover(item: $setup) { setup in
            BattleView(setup: setup)
        }
    }

    private func state(of floor: Int) -> FloorRow.State {
        if floor <= app.trainer.towerBest { return .cleared }
        if floor == app.nextTowerFloor && !app.isTowerComplete { return .current }
        return .locked
    }

    private var header: some View {
        HStack(alignment: .center) {
            CircleIconButton(systemName: "xmark", size: 40) { dismiss() }
                .accessibilityLabel(Text("關閉"))
            Spacer()
            VStack(spacing: 0) {
                Text("TOWER")
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .tracking(4)
                    .foregroundStyle(Theme.goldGradient)
                Text("挑戰塔")
                    .font(AppFont.display(26))
                    .foregroundStyle(Theme.textPrimary)
            }
            Spacer()
            VStack(spacing: 0) {
                Text("最高").font(AppFont.ui(11)).foregroundStyle(Theme.textSecondary)
                Text(verbatim: app.trainer.towerBest > 0 ? "\(app.trainer.towerBest)F" : "—")
                    .font(AppFont.number(20))
                    .foregroundStyle(Theme.goldGradient)
                    .contentTransition(.numericText())
            }
            .frame(width: 40)
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 6)
    }

    // MARK: 下方的挑戰面板

    @ViewBuilder
    private func challengePanel(floor: Int) -> some View {
        VStack(spacing: 14) {
            if app.isTowerComplete {
                VStack(spacing: 6) {
                    Image(systemName: "crown.fill")
                        .font(.system(size: 34))
                        .foregroundStyle(Theme.goldGradient)
                    Text("你已經登上塔頂！")
                        .font(AppFont.title(20))
                        .foregroundStyle(Theme.textPrimary)
                    Text("50 層全部通過，真正的萬物大師。")
                        .font(AppFont.ui(14))
                        .foregroundStyle(Theme.textSecondary)
                }
                .padding(.vertical, 8)
            } else {
                let team = Tower.team(floor: floor, templates: GameContent.demoSpecies + GameContent.npcSpecies)
                let reward = Tower.reward(floor: floor)
                let boss = Tower.isBoss(floor)
                HStack(alignment: .firstTextBaseline) {
                    Text("第 \(floor) 層")
                        .font(AppFont.display(24))
                        .foregroundStyle(Theme.textPrimary)
                    if boss {
                        Label("守關者", systemImage: "crown.fill")
                            .font(AppFont.title(12))
                            .foregroundStyle(Theme.ink)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(LinearGradient(colors: [Element.dark.color, Color(hex: 0xFF8FC8)], startPoint: .leading, endPoint: .trailing)))
                    }
                    Spacer()
                    Text("戰力 \(team.reduce(0) { $0 + $1.power })")
                        .font(AppFont.ui(13))
                        .foregroundStyle(Theme.textSecondary)
                }
                HStack(spacing: 10) {
                    ForEach(Array(team.enumerated()), id: \.element.id) { index, snapshot in
                        EnemySlot(snapshot: snapshot, isBoss: boss && index == 0)
                    }
                }
                HStack(spacing: 10) {
                    Text("首次通過").font(AppFont.ui(12)).foregroundStyle(Theme.textTertiary)
                    Text(verbatim: "+\(reward.exp) EXP")
                        .font(AppFont.number(14))
                        .foregroundStyle(Theme.goldGradient)
                    if reward.candies > 0 { CandyCount(count: reward.candies, size: 14) }
                    Spacer()
                }
                Button {
                    Haptics.impact(.medium)
                    setup = AppModel.towerSetup(floor: floor)
                } label: {
                    Label("挑戰第 \(floor) 層", systemImage: "bolt.fill")
                }
                .buttonStyle(GoldButtonStyle(height: 50))
                .disabled(monsters.isEmpty)
                if monsters.isEmpty {
                    Text("先去捕捉物靈，才能組隊對戰喔！")
                        .font(AppFont.ui(12))
                        .foregroundStyle(Theme.textSecondary)
                }
            }
        }
        .padding(18)
        .background {
            UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28, style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay(UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28, style: .continuous).fill(Theme.bgTop.opacity(0.8)))
                .overlay(alignment: .top) {
                    LinearGradient(colors: [.clear, Theme.gold.opacity(0.5), .clear], startPoint: .leading, endPoint: .trailing)
                        .frame(height: 1)
                }
                .ignoresSafeArea(edges: .bottom)
        }
    }
}

// MARK: - 塔的每一層

private struct FloorRow: View {
    enum State { case cleared, current, locked }
    let floor: Int
    let state: State
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let boss = Tower.isBoss(floor)
        HStack(spacing: 14) {
            Text(verbatim: "\(floor)")
                .font(AppFont.number(boss ? 22 : 18))
                .foregroundStyle(numberStyle)
                .frame(width: 44)
            VStack(alignment: .leading, spacing: 2) {
                Group {
                    if boss {
                        Text("守關者之層")
                    } else {
                        Text("Lv \(Tower.level(for: floor)) 對手")
                    }
                }
                .font(AppFont.title(boss ? 15 : 14))
                .foregroundStyle(state == .locked ? Theme.textTertiary : state == .current ? Theme.ink : Theme.textPrimary)   // 目前樓層是金底
                if boss {
                    let reward = Tower.reward(floor: floor)
                    HStack(spacing: 6) {
                        Text("Lv \(Tower.level(for: floor) + 3)")
                            .font(AppFont.ui(11))
                            .foregroundStyle(state == .current ? Theme.ink.opacity(0.75) : Theme.textSecondary)
                        CandyCount(count: reward.candies, size: 11)
                            .opacity(state == .cleared ? 0.4 : 1)
                    }
                }
            }
            Spacer()
            statusIcon
        }
        .padding(.horizontal, 16)
        .frame(height: boss ? 66 : 54)
        .background { slab(boss: boss) }
        .padding(.horizontal, boss ? -10 : 0)
        .padding(.vertical, 4)
        .background(alignment: .center) {
            // 貫穿每層的中柱
            Rectangle()
                .fill(LinearGradient(colors: [Theme.border.opacity(0.6), Theme.border.opacity(0.2)], startPoint: .top, endPoint: .bottom))
                .frame(width: 6)
        }
        .accessibilityElement(children: .combine)
    }

    private var numberStyle: AnyShapeStyle {
        switch state {
        case .cleared: AnyShapeStyle(Theme.goldGradient)
        case .current: AnyShapeStyle(Theme.ink)
        case .locked: AnyShapeStyle(Theme.textTertiary)
        }
    }

    @ViewBuilder
    private var statusIcon: some View {
        switch state {
        case .cleared:
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 20))
                .foregroundStyle(Theme.goldGradient)
        case .current:
            Text("挑戰中")
                .font(AppFont.title(12))
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Capsule().fill(Theme.goldGradient))
                .conditionalEffect(.repeat(.glow(color: Theme.gold, radius: 10), every: 1.6), condition: !reduceMotion)
        case .locked:
            Image(systemName: Tower.isBoss(floor) ? "crown.fill" : "lock.fill")
                .font(.system(size: 15))
                .foregroundStyle(Tower.isBoss(floor) ? AnyShapeStyle(Element.dark.color.opacity(0.7)) : AnyShapeStyle(Theme.textTertiary))
        }
    }

    private func slab(boss: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: boss ? 18 : 14, style: .continuous)
        return shape
            .fill(fill(boss: boss))
            .overlay {
                // 磚石的上緣亮邊
                shape.strokeBorder(
                    LinearGradient(colors: [.white.opacity(state == .locked ? 0.08 : 0.25), .clear], startPoint: .top, endPoint: .bottom),
                    lineWidth: 1
                )
            }
            .overlay {
                if state == .current {
                    shape.strokeBorder(Theme.goldGradient, lineWidth: 2)
                } else if boss {
                    shape.strokeBorder(Element.dark.color.opacity(state == .locked ? 0.35 : 0.7), lineWidth: 1.2)
                }
            }
            .shadow(color: state == .current ? Theme.gold.opacity(0.45) : .clear, radius: 14)
    }

    private func fill(boss: Bool) -> AnyShapeStyle {
        switch state {
        case .current:
            AnyShapeStyle(LinearGradient(colors: [Theme.goldLight, Theme.gold, Theme.goldDeep], startPoint: .topLeading, endPoint: .bottomTrailing).opacity(0.92))
        case .cleared:
            AnyShapeStyle(LinearGradient(colors: [Theme.surfaceRaised, Theme.surface], startPoint: .top, endPoint: .bottom))
        case .locked:
            boss
                ? AnyShapeStyle(LinearGradient(colors: [Color(hex: 0x2A1D55), Color(hex: 0x1A1440)], startPoint: .top, endPoint: .bottom))
                : AnyShapeStyle(Theme.bgTop.opacity(0.85))
        }
    }
}

/// 塔頂的尖頂與星星
private struct TowerTop: View {
    var body: some View {
        VStack(spacing: -2) {
            Image(systemName: "star.fill")
                .font(.system(size: 22))
                .foregroundStyle(Theme.goldGradient)
                .shadow(color: Theme.gold.opacity(0.8), radius: 10)
            Triangle()
                .fill(LinearGradient(colors: [Element.dark.color.opacity(0.8), Color(hex: 0x2A1D55)], startPoint: .top, endPoint: .bottom))
                .overlay(Triangle().stroke(Element.dark.color.opacity(0.6), lineWidth: 1))
                .frame(width: 140, height: 70)
        }
        .padding(.bottom, 4)
    }
}

/// 塔的地基
private struct TowerBase: View {
    var body: some View {
        VStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(LinearGradient(colors: [Theme.surfaceRaised, Theme.bgTop], startPoint: .top, endPoint: .bottom))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.border, lineWidth: 1))
                .frame(height: 18)
                .padding(.horizontal, -18)
            Text("入口")
                .font(AppFont.ui(12))
                .foregroundStyle(Theme.textTertiary)
        }
        .padding(.top, 6)
    }
}

private struct EnemySlot: View {
    let snapshot: MonsterSnapshot
    let isBoss: Bool

    var body: some View {
        VStack(spacing: 4) {
            ZStack(alignment: .topTrailing) {
                ZStack {
                    ElementStage(element: snapshot.element, intensity: 0.6)
                    MonsterArtView(snapshot: snapshot).padding(8)
                }
                .frame(height: 70)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(isBoss ? AnyShapeStyle(LinearGradient(colors: [Element.dark.color, Color(hex: 0xFF8FC8)], startPoint: .top, endPoint: .bottom)) : AnyShapeStyle(Color.white.opacity(0.1)), lineWidth: isBoss ? 2 : 1)
                }
                if isBoss {
                    Image(systemName: "crown.fill")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Theme.goldGradient)
                        .padding(5)
                        .background(Circle().fill(Theme.bgTop))
                        .offset(x: 4, y: -4)
                }
            }
            Text(snapshot.name)
                .font(AppFont.title(12))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            HStack(spacing: 3) {
                ElementDot(element: snapshot.element, size: 6)
                Text(verbatim: "Lv \(snapshot.level)")
                    .font(AppFont.number(10, weight: .semibold))
                    .foregroundStyle(Theme.textSecondary)
            }
        }
        .frame(maxWidth: .infinity)
    }
}
