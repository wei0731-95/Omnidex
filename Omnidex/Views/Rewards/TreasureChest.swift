import SwiftUI
import Pow

/// 程式畫的寶箱：關著、晃動（可以開）、打開三種樣子
struct TreasureChest: View {
    var state: QuestChest.State
    var size: CGFloat = 64
    @State private var wobble = 0

    private var isOpen: Bool { state == .opened }
    private var isReady: Bool { state == .ready }

    var body: some View {
        let w = size, h = size * 0.78
        ZStack {
            if isReady || isOpen {
                Circle()
                    .fill(RadialGradient(colors: [Theme.gold.opacity(isReady ? 0.6 : 0.35), .clear], center: .center, startRadius: 2, endRadius: size * 0.75))
                    .frame(width: size * 1.5, height: size * 1.5)
            }
            ZStack(alignment: .bottom) {
                // 打開後從裡面透出來的光
                if isOpen {
                    Ellipse()
                        .fill(RadialGradient(colors: [.white, Theme.goldLight, Theme.gold.opacity(0)], center: .center, startRadius: 0, endRadius: w * 0.45))
                        .frame(width: w * 0.9, height: h * 0.55)
                        .offset(y: -h * 0.4)
                }
                // 箱蓋：打開時往後翻
                lid(w: w, h: h * 0.42)
                    .rotation3DEffect(.degrees(isOpen ? 72 : 0), axis: (x: 1, y: 0, z: 0), anchor: .bottom, perspective: 0.5)
                    .offset(y: -h * 0.56)
                base(w: w, h: h * 0.58)
            }
            .frame(width: w, height: h, alignment: .bottom)
            .saturation(state == .opened || isReady ? 1 : 0.45)
            .opacity(isReady || isOpen ? 1 : 0.75)
        }
        .frame(width: size, height: size)
        .keyframeAnimator(initialValue: 0.0, trigger: wobble) { content, angle in
            content.rotationEffect(.degrees(angle), anchor: .bottom)
        } keyframes: { _ in
            KeyframeTrack {
                CubicKeyframe(-9, duration: 0.08)
                CubicKeyframe(9, duration: 0.12)
                CubicKeyframe(-7, duration: 0.12)
                CubicKeyframe(5, duration: 0.12)
                SpringKeyframe(0, duration: 0.3)
            }
        }
        .task(id: isReady) {
            // 可以開的時候隔一陣子抖一下
            while isReady, !Task.isCancelled, !Motion.isReduced {
                try? await Task.sleep(for: .seconds(1.8))
                guard !Task.isCancelled else { return }
                wobble += 1
            }
        }
        .accessibilityHidden(true)
    }

    private var wood: LinearGradient {
        LinearGradient(colors: [Color(hex: 0x8A5BD6), Color(hex: 0x4B2F96)], startPoint: .top, endPoint: .bottom)
    }

    private func lid(w: CGFloat, h: CGFloat) -> some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: h * 0.75, bottomLeadingRadius: 2, bottomTrailingRadius: 2, topTrailingRadius: h * 0.75)
        return shape.fill(wood)
            .overlay(alignment: .center) { bands(w: w) }
            .clipShape(shape)
            .overlay(shape.strokeBorder(Theme.goldGradient, lineWidth: size * 0.045))
            .frame(width: w, height: h)
    }

    private func base(w: CGFloat, h: CGFloat) -> some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: 2, bottomLeadingRadius: h * 0.2, bottomTrailingRadius: h * 0.2, topTrailingRadius: 2)
        return shape.fill(LinearGradient(colors: [Color(hex: 0x6B43B8), Color(hex: 0x35206F)], startPoint: .top, endPoint: .bottom))
            .overlay { bands(w: w) }
            .clipShape(shape)
            .overlay(shape.strokeBorder(Theme.goldGradient, lineWidth: size * 0.045))
            .overlay(alignment: .top) {
                RoundedRectangle(cornerRadius: size * 0.05)
                    .fill(Theme.goldGradient)
                    .frame(width: size * 0.2, height: size * 0.23)
                    .overlay(Circle().fill(Theme.ink.opacity(0.8)).frame(width: size * 0.07))
                    .offset(y: isOpen ? size * 0.03 : -size * 0.08)
            }
            .frame(width: w, height: h)
    }

    private func bands(w: CGFloat) -> some View {
        HStack(spacing: w * 0.5) {
            ForEach(0..<2, id: \.self) { _ in
                Rectangle().fill(Theme.gold.opacity(0.75)).frame(width: w * 0.07)
            }
        }
    }
}

/// 今日任務的寶箱卡：三個任務都領完就能打開
struct QuestChestCard: View {
    @Environment(AppModel.self) private var app
    var claimed: Int
    var total: Int
    @State private var burst = 0

    var body: some View {
        let state = app.questChestState
        HStack(spacing: 16) {
            TreasureChest(state: state, size: 62)
                .background { BurstParticles(color: Theme.gold, trigger: burst).frame(width: 220, height: 220) }
            VStack(alignment: .leading, spacing: 7) {
                Text("任務寶箱").font(AppFont.title(17)).foregroundStyle(Theme.textPrimary)
                Group {
                    switch state {
                    case .locked: Text("今天的任務都領完就能打開")
                    case .ready: Text("全部完成了，快打開看看！")
                    case .opened: Text("今天已經打開了，明天再來")
                    }
                }
                .font(AppFont.ui(12))
                .foregroundStyle(state == .ready ? Theme.goldLight : Theme.textSecondary)
                HStack(spacing: 5) {
                    ForEach(0..<max(1, total), id: \.self) { index in
                        let lit = index < claimed
                        Capsule()
                            .fill(lit ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(Color.white.opacity(0.12)))
                            .frame(height: 6)
                            .shadow(color: lit ? Theme.gold.opacity(0.6) : .clear, radius: 4)
                    }
                }
            }
            if state == .ready {
                Button("打開") {
                    withAnimation(.spring(duration: 0.55, bounce: 0.4)) { _ = app.openQuestChest() }
                    burst += 1
                    app.showToast(
                        icon: "shippingbox.fill", title: String(localized: "打開任務寶箱"),
                        message: String(localized: "獲得 \(QuestChest.candies) 顆經驗糖果"), tint: Theme.gold
                    )
                }
                .buttonStyle(PillButtonStyle(filled: true))
                .transition(.movingParts.pop(Theme.gold))
            } else {
                CandyCount(count: QuestChest.candies, size: 17)
                    .opacity(state == .opened ? 0.45 : 1)
            }
        }
        .padding(14)
        .glassCard(cornerRadius: 20, border: state == .ready ? [Theme.goldLight, Theme.gold.opacity(0.3), Theme.goldDeep] : nil)
        .shineSweep(state == .ready, cornerRadius: 20, period: 3.5, opacity: 0.3)
        .animation(.spring(duration: 0.45), value: state)
    }
}
