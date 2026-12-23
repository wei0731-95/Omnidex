import SwiftUI

/// 一次升級的前後對照
struct LevelUpEvent: Identifiable, Equatable {
    let id = UUID()
    var monster: Monster
    var fromLevel: Int
    var toLevel: Int
    var fromPower: Int
    var toPower: Int

    var name: String { monster.name }
    var element: Element { monster.element }
}

/// 物靈升級：物靈在光芒裡跳一下，字一個一個落下、戰力往上跳。點一下可以跳過。
struct LevelUpOverlay: View {
    let event: LevelUpEvent
    var onDone: () -> Void

    @State private var shown = false
    @State private var ring = false
    @State private var level = 0
    @State private var power = 0
    @State private var burst = 0
    @State private var leaving = false
    @State private var hop = 0

    private let letters = Array("LEVEL UP!")

    var body: some View {
        ZStack {
            Theme.bgTop.opacity(shown && !leaving ? 0.95 : 0).ignoresSafeArea()

            VStack(spacing: 14) {
                hero
                    .zIndex(-1)
                HStack(spacing: 1) {
                    ForEach(Array(letters.enumerated()), id: \.offset) { index, letter in
                        Text(verbatim: String(letter))
                            .font(.system(size: 40, weight: .black, design: .rounded))
                            .foregroundStyle(Theme.goldGradient)
                            .shadow(color: Theme.gold.opacity(0.8), radius: 10)
                            .frame(minWidth: letter == " " ? 12 : 0)
                            .offset(y: shown ? 0 : -70)
                            .opacity(shown ? 1 : 0)
                            .animation(Motion.isReduced ? .easeOut(duration: 0.2) : .spring(duration: 0.5, bounce: 0.5).delay(Double(index) * 0.035), value: shown)
                    }
                }
                .accessibilityElement()
                .accessibilityLabel(Text("升級了"))

                Text(event.name)
                    .font(AppFont.title(20))
                    .foregroundStyle(Theme.textPrimary)

                HStack(spacing: 14) {
                    Text(verbatim: "Lv \(event.fromLevel)")
                        .font(AppFont.number(20))
                        .foregroundStyle(Theme.textSecondary)
                    Image(systemName: "arrow.right")
                        .font(.system(size: 16, weight: .heavy))
                        .foregroundStyle(event.element.color)
                    Text(verbatim: "Lv \(level)")
                        .font(AppFont.number(34))
                        .foregroundStyle(Theme.textPrimary)
                        .contentTransition(.numericText(value: Double(level)))
                }
                HStack(spacing: 8) {
                    Text("戰力").font(AppFont.ui(14)).foregroundStyle(Theme.textSecondary)
                    Text(verbatim: "\(power)")
                        .font(AppFont.number(20))
                        .foregroundStyle(Theme.goldGradient)
                        .contentTransition(.numericText(value: Double(power)))
                    Text(verbatim: "+\(event.toPower - event.fromPower)")
                        .font(AppFont.number(14, weight: .bold))
                        .foregroundStyle(Theme.success)
                        .opacity(power == event.toPower ? 1 : 0)
                }
            }
            .scaleEffect(leaving ? 1.12 : shown ? 1 : 0.85)
            .opacity(leaving ? 0 : shown ? 1 : 0)
        }
        .contentShape(Rectangle())
        .onTapGesture { leave() }
        .task { await run() }
    }

    /// 光芒、擴散的光圈和物靈本人
    private var hero: some View {
        LivingArt(trigger: hop) {
            MonsterArtView(monster: event.monster)
        }
        .frame(width: 200, height: 200)
        .scaleEffect(shown ? 1 : 0.5, anchor: .bottom)
        .background {
            ZStack {
                LightRays(color: event.element.color, count: 16)
                    .frame(width: 620, height: 620)
                    .mask(RadialGradient(colors: [.black, .clear], center: .center, startRadius: 40, endRadius: 300))
                    .opacity(shown ? 0.8 : 0)
                    .scaleEffect(shown ? 1 : 0.3)
                Circle()
                    .fill(RadialGradient(colors: [event.element.color.opacity(0.55), .clear], center: .center, startRadius: 0, endRadius: 150))
                    .frame(width: 300, height: 300)
                ForEach(0..<2, id: \.self) { index in
                    Circle()
                        .strokeBorder(event.element.color.opacity(ring ? 0 : 0.9), lineWidth: ring ? 1 : 10)
                        .frame(width: 120, height: 120)
                        .scaleEffect(ring ? 3.4 : 0.3)
                        .animation(Motion.isReduced ? nil : .easeOut(duration: 0.9).delay(Double(index) * 0.16), value: ring)
                }
                BurstParticles(color: event.element.color, trigger: burst)
                    .frame(width: 420, height: 420)
            }
        }
        .allowsHitTesting(false)
    }

    private func run() async {
        level = event.fromLevel
        power = event.fromPower
        SoundFX.shared.play(.levelUp)
        withAnimation(.spring(duration: 0.45, bounce: 0.35)) { shown = true }
        ring = true
        burst += 1
        try? await Task.sleep(for: .seconds(0.5))
        guard !Task.isCancelled else { return }
        Haptics.success()
        if !Motion.isReduced { hop += 1 }
        withAnimation(.spring(duration: 0.5, bounce: 0.4)) { level = event.toLevel }
        try? await Task.sleep(for: .seconds(0.25))
        withAnimation(.easeOut(duration: 0.6)) { power = event.toPower }
        try? await Task.sleep(for: .seconds(1.5))
        guard !Task.isCancelled else { return }
        leave()
    }

    private func leave() {
        guard !leaving else { return }
        withAnimation(.easeIn(duration: 0.22)) { leaving = true }
        Task {
            try? await Task.sleep(for: .seconds(0.24))
            onDone()
        }
    }
}

extension View {
    /// 有升級事件時，在整個畫面上播放升級演出
    func levelUpOverlay(_ event: Binding<LevelUpEvent?>) -> some View {
        overlay {
            if let current = event.wrappedValue {
                LevelUpOverlay(event: current) { event.wrappedValue = nil }
                    .id(current.id)
            }
        }
    }
}
