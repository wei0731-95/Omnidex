import SwiftUI
import SwiftData

private struct GridKey: Hashable {
    let element: Element
    let material: Material
}

/// 6 屬性 × 8 材質的收集格，像集點卡一樣把格子點亮
struct CollectionGridView: View {
    @Query(sort: \Monster.dexNumber) private var monsters: [Monster]
    @Environment(\.dismiss) private var dismiss
    @State private var selected: GridKey?

    private var groups: [GridKey: [Monster]] {
        Dictionary(grouping: monsters) { GridKey(element: $0.element, material: $0.material) }
    }

    var body: some View {
        let groups = groups
        let total = Element.allCases.count * Material.allCases.count
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                ScreenHeader(eyebrow: "COLLECTION", title: String(localized: "收集格")) {
                    VStack(alignment: .trailing, spacing: 0) {
                        HStack(alignment: .firstTextBaseline, spacing: 2) {
                            Text(verbatim: "\(groups.count)").font(AppFont.number(30)).foregroundStyle(Theme.textPrimary)
                            Text(verbatim: "/\(total)").font(AppFont.number(16)).foregroundStyle(Theme.textSecondary)
                        }
                        Text("已點亮").font(AppFont.ui(13)).foregroundStyle(Theme.textSecondary)
                    }
                }

                Text("每一格是一種「屬性 × 材質」的組合。拍下不同材質的物品、在不同時間與天氣捕捉，把整張星圖點亮吧！")
                    .font(AppFont.ui(14))
                    .foregroundStyle(Theme.textSecondary)

                grid(groups)
                    .padding(14)
                    .glassCard(cornerRadius: 20)

                detail(groups)
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 30)
        }
        .clearNavigationBackground()
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden()
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button { dismiss() } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(Theme.textPrimary)
                }
                .accessibilityLabel(Text("返回"))
            }
        }
    }

    private func grid(_ groups: [GridKey: [Monster]]) -> some View {
        Grid(horizontalSpacing: 4, verticalSpacing: 4) {
            GridRow {
                Color.clear.frame(width: 22, height: 22)
                ForEach(Material.allCases) { material in
                    Image(systemName: material.symbol)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.textSecondary)
                        .frame(maxWidth: .infinity)
                        .accessibilityLabel(Text(material.displayName))
                }
            }
            ForEach(Element.allCases) { element in
                GridRow {
                    Image(systemName: element.symbol)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(element.color)
                        .frame(width: 22)
                        .accessibilityLabel(Text(element.displayName))
                    ForEach(Material.allCases) { material in
                        let key = GridKey(element: element, material: material)
                        GridCell(element: element, best: groups[key]?.max { $0.power < $1.power }, count: groups[key]?.count ?? 0, isSelected: selected == key)
                            .onTapGesture {
                                Haptics.selection()
                                withAnimation(.spring(duration: 0.35)) { selected = selected == key ? nil : key }
                            }
                            .accessibilityElement()
                            .accessibilityLabel(Text("\(element.name) × \(material.name)"))
                            .accessibilityValue(Text(groups[key] == nil ? String(localized: "未點亮") : String(localized: "\(groups[key]?.count ?? 0) 隻")))
                            .accessibilityAddTraits(.isButton)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func detail(_ groups: [GridKey: [Monster]]) -> some View {
        if let selected {
            let list = groups[selected] ?? []
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    ElementChip(element: selected.element)
                    Text(verbatim: "×").foregroundStyle(Theme.textTertiary)
                    MaterialChip(material: selected.material)
                    Spacer()
                }
                if list.isEmpty {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "lightbulb.fill").foregroundStyle(Theme.gold)
                        Text(hint(for: selected))
                            .font(AppFont.ui(14))
                            .foregroundStyle(Theme.textSecondary)
                    }
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(list) { monster in
                                VStack(spacing: 4) {
                                    ZStack {
                                        ElementStage(element: monster.element, intensity: 0.6)
                                        MonsterArtView(monster: monster, size: .tile).padding(8)
                                    }
                                    .frame(width: 84, height: 84)
                                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                    Text(monster.name)
                                        .font(AppFont.title(12))
                                        .foregroundStyle(Theme.textPrimary)
                                        .lineLimit(1)
                                        .frame(width: 84)
                                    Text(verbatim: "Lv \(monster.level)")
                                        .font(AppFont.number(10, weight: .semibold))
                                        .foregroundStyle(Theme.textSecondary)
                                }
                            }
                        }
                    }
                }
            }
            .padding(16)
            .glassCard(cornerRadius: 20, border: [selected.element.color.opacity(0.6), Theme.border.opacity(0.4)])
            .transition(.opacity.combined(with: .move(edge: .top)))
        } else {
            Text("點一下格子看看裡面有誰，或是要怎麼找到牠。")
                .font(AppFont.ui(13))
                .foregroundStyle(Theme.textTertiary)
                .frame(maxWidth: .infinity)
        }
    }

    /// 告訴玩家這格要怎麼拿到（依照屬性的抽選規則）
    private func hint(for key: GridKey) -> String {
        let material = key.material.name
        let element = key.element.name
        if key.material.elementAffinity == key.element {
            return String(localized: "\(material)物品本來就容易帶有\(element)屬性，多拍幾件試試！")
        }
        switch key.element {
        case .dark: return String(localized: "深夜（22 點到 5 點）拍\(material)物品，比較容易出現暗屬性。")
        case .light: return String(localized: "中午（11 點到 14 點）拍\(material)物品，比較容易出現光屬性。")
        case .water: return String(localized: "下雨天拍\(material)物品，比較容易出現水屬性。")
        default: return String(localized: "\(element)屬性的\(material)物靈比較少見，多拍幾件碰碰運氣！")
        }
    }
}

private struct GridCell: View {
    let element: Element
    let best: Monster?
    let count: Int
    let isSelected: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        ZStack {
            if let best {
                shape.fill(RadialGradient(colors: [element.color.opacity(0.55), element.deepColor.opacity(0.9)], center: .center, startRadius: 0, endRadius: 26))
                MonsterArtView(monster: best, size: .tile)
                    .padding(3)
                if count > 1 {
                    Text(verbatim: "\(count)")
                        .font(.system(size: 8, weight: .heavy, design: .rounded))
                        .foregroundStyle(Theme.ink)
                        .padding(.horizontal, 3)
                        .background(Capsule().fill(Color.white.opacity(0.85)))
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                        .padding(2)
                }
            } else {
                shape.fill(Color.black.opacity(0.25))
                shape.strokeBorder(element.color.opacity(0.18), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .overlay {
            if isSelected { shape.strokeBorder(Color.white, lineWidth: 2) }
            else if best != nil { shape.strokeBorder(element.color.opacity(0.8), lineWidth: 1) }
        }
        .shadow(color: best != nil ? element.color.opacity(0.35) : .clear, radius: 4)
        .contentShape(shape)
    }
}
