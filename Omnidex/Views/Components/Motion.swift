import SwiftUI

/// 全 App 共用的動畫：依序進場、數字滾動、流光、捲動時的縮放。
/// 開了省電模式或系統的「減少動態效果」時，一律改成直接顯示或只淡入。

@MainActor
enum Motion {
    static var isReduced: Bool { EffectsMode.shared.isReduced || UIAccessibility.isReduceMotionEnabled }

    static let pop = Animation.spring(duration: 0.5, bounce: 0.35)
    static let settle = Animation.spring(duration: 0.55, bounce: 0.18)
}

// MARK: - 依序進場

/// 從下方浮上來。`index` 越大越晚出現，一整頁看起來像一張一張發牌。
struct Entrance: ViewModifier {
    var index: Int
    var distance: CGFloat
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown ? 0 : distance)
            .scaleEffect(shown ? 1 : 0.95, anchor: .top)
            .onAppear {
                guard !shown else { return }
                if Motion.isReduced {
                    withAnimation(.easeOut(duration: 0.2)) { shown = true }
                } else {
                    withAnimation(Motion.settle.delay(Double(min(index, 9)) * 0.055)) { shown = true }
                }
            }
    }
}

/// 切換分頁時，內容從按下的方向滑進來一小段
struct TabArrival: ViewModifier {
    var isSelected: Bool
    /// 1 是從右邊來，-1 是從左邊來
    var direction: CGFloat
    @State private var progress: CGFloat = 1

    func body(content: Content) -> some View {
        content
            .opacity(0.35 + 0.65 * progress)
            .offset(x: (1 - progress) * 34 * direction)
            .onChange(of: isSelected) { _, selected in
                guard selected, !Motion.isReduced else { return }
                progress = 0
                withAnimation(.spring(duration: 0.42, bounce: 0.16)) { progress = 1 }
            }
    }
}

extension View {
    func entrance(_ index: Int = 0, distance: CGFloat = 28) -> some View {
        modifier(Entrance(index: index, distance: distance))
    }

    /// 捲動時，剛進畫面的卡片由小變大
    @ViewBuilder
    func scrollRise() -> some View {
        if Motion.isReduced {
            self
        } else {
            scrollTransition(.interactive.threshold(.visible(0.12))) { content, phase in
                content
                    .scaleEffect(phase.isIdentity ? 1 : 0.93)
                    .opacity(phase.isIdentity ? 1 : 0.55)
                    .offset(y: phase.value * 10)
            }
        }
    }
}

// MARK: - 數字滾動

/// 會一路數上去的數字（出現時從 0 開始，之後從舊值數到新值）
struct CountUp: View {
    var value: Int
    var duration: Double = 0.9
    var delay: Double = 0
    @State private var shown: Double = 0

    var body: some View {
        RollingNumber(value: shown)
            .onAppear {
                guard shown == 0 else { return }
                roll(to: value, delay: delay)
            }
            .onChange(of: value) { _, new in roll(to: new, delay: 0) }
            .accessibilityLabel(Text(verbatim: "\(value)"))
    }

    private func roll(to target: Int, delay: Double) {
        if Motion.isReduced {
            shown = Double(target)
        } else {
            withAnimation(.easeOut(duration: duration).delay(delay)) { shown = Double(target) }
        }
    }
}

private struct RollingNumber: View, Animatable {
    var value: Double

    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View {
        Text(verbatim: "\(Int(value.rounded()))")
    }
}

/// 從 0 長出來的進度（長條、圓環共用）：把 0…1 的進度交給內容去畫
struct GrowingProgress<Content: View>: View {
    var value: Double
    var delay: Double = 0
    /// 放在捲動頁比較下面的位置時，捲到看得見才開始長
    var whenVisible = false
    @ViewBuilder var content: (Double) -> Content
    @State private var shown: Double = 0
    @State private var started = false

    var body: some View {
        content(shown)
            .onAppear { if !whenVisible { start() } }
            .onScrollVisibilityChange(threshold: 0.35) { if whenVisible && $0 { start() } }
            .onChange(of: value) { _, new in if started { grow(to: new, delay: 0) } }
    }

    private func start() {
        guard !started else { return }
        started = true
        grow(to: value, delay: delay)
    }

    private func grow(to target: Double, delay: Double) {
        if Motion.isReduced {
            shown = target
        } else {
            withAnimation(.spring(duration: 0.9, bounce: 0.15).delay(delay)) { shown = target }
        }
    }
}

// MARK: - 流光

/// 每隔幾秒掃過一道斜斜的反光（傳說卡、可領取的獎勵）
struct ShineSweep: ViewModifier {
    var isActive: Bool
    var cornerRadius: CGFloat
    var period: Double
    var opacity: Double
    @State private var sweep = false

    func body(content: Content) -> some View {
        content.overlay {
            if isActive && !Motion.isReduced {
                GeometryReader { proxy in
                    let width = proxy.size.width
                    LinearGradient(
                        stops: [
                            .init(color: .clear, location: 0),
                            .init(color: .white.opacity(opacity * 0.35), location: 0.38),
                            .init(color: .white.opacity(opacity), location: 0.5),
                            .init(color: .white.opacity(opacity * 0.35), location: 0.62),
                            .init(color: .clear, location: 1),
                        ],
                        startPoint: .leading, endPoint: .trailing
                    )
                    .frame(width: width * 0.45, height: proxy.size.height * 1.6)
                    .rotationEffect(.degrees(18))
                    // 只有前段會經過卡片，其餘時間停在外面，看起來就是「隔一陣子閃一下」
                    .offset(x: sweep ? width * 4.5 : -width * 0.8, y: -proxy.size.height * 0.3)
                }
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                .blendMode(.plusLighter)
                .allowsHitTesting(false)
                .onAppear {
                    withAnimation(.linear(duration: period).repeatForever(autoreverses: false)) { sweep = true }
                }
            }
        }
    }
}

extension View {
    func shineSweep(_ isActive: Bool = true, cornerRadius: CGFloat = 20, period: Double = 5, opacity: Double = 0.35) -> some View {
        modifier(ShineSweep(isActive: isActive, cornerRadius: cornerRadius, period: period, opacity: opacity))
    }
}

// MARK: - 活著的物靈

/// 會呼吸、被點會跳的物靈。腳底固定，身體上下伸縮，比整張圖上下飄更像活的。
struct LivingArt<Art: View>: View {
    enum Reaction: CaseIterable { case jump, wiggle, spin, squish }

    /// 每加一就做一次動作
    var trigger: Int
    var reaction: Reaction = .jump
    /// 呼吸的相位錯開，一排物靈才不會整齊劃一
    var phase: Double = 0
    @ViewBuilder var art: () -> Art
    @State private var breathe = false

    private struct Pose {
        var y: CGFloat = 0
        var scaleX: CGFloat = 1
        var scaleY: CGFloat = 1
        var angle: Double = 0
        var turn: Double = 0
    }

    var body: some View {
        art()
            .scaleEffect(x: breathe ? 1.018 : 0.992, y: breathe ? 0.982 : 1.022, anchor: .bottom)
            .keyframeAnimator(initialValue: Pose(), trigger: trigger) { content, pose in
                content
                    .scaleEffect(x: pose.scaleX, y: pose.scaleY, anchor: .bottom)
                    .rotationEffect(.degrees(pose.angle), anchor: .bottom)
                    .rotation3DEffect(.degrees(pose.turn), axis: (x: 0, y: 1, z: 0), perspective: 0.4)
                    .offset(y: pose.y)
            } keyframes: { _ in
                KeyframeTrack(\.y) {
                    SpringKeyframe(0, duration: 0.12)
                    SpringKeyframe(height, duration: 0.24, spring: .init(duration: 0.3, bounce: 0.1))
                    SpringKeyframe(0, duration: 0.4, spring: .init(duration: 0.35, bounce: 0.45))
                }
                KeyframeTrack(\.scaleX) {
                    SpringKeyframe(1 + squash, duration: 0.12)
                    SpringKeyframe(1 - squash * 0.6, duration: 0.2)
                    SpringKeyframe(1 + squash * 0.7, duration: 0.16)
                    SpringKeyframe(1, duration: 0.35, spring: .init(duration: 0.3, bounce: 0.5))
                }
                KeyframeTrack(\.scaleY) {
                    SpringKeyframe(1 - squash, duration: 0.12)
                    SpringKeyframe(1 + squash * 0.7, duration: 0.2)
                    SpringKeyframe(1 - squash * 0.6, duration: 0.16)
                    SpringKeyframe(1, duration: 0.35, spring: .init(duration: 0.3, bounce: 0.5))
                }
                KeyframeTrack(\.angle) {
                    LinearKeyframe(0, duration: 0.08)
                    CubicKeyframe(-lean, duration: 0.12)
                    CubicKeyframe(lean, duration: 0.16)
                    CubicKeyframe(-lean * 0.6, duration: 0.16)
                    CubicKeyframe(0, duration: 0.2)
                }
                KeyframeTrack(\.turn) {
                    LinearKeyframe(0, duration: 0.12)
                    CubicKeyframe(turn, duration: 0.5)
                }
            }
            .onAppear {
                guard !Motion.isReduced else { return }
                withAnimation(.easeInOut(duration: 1.7).repeatForever(autoreverses: true).delay(phase)) { breathe = true }
            }
    }

    private var height: CGFloat {
        switch reaction {
        case .jump: -46
        case .spin: -34
        case .wiggle, .squish: 0
        }
    }

    private var squash: CGFloat { reaction == .squish ? 0.2 : reaction == .wiggle ? 0.04 : 0.11 }
    private var lean: Double { reaction == .wiggle ? 11 : 0 }
    private var turn: Double { reaction == .spin ? 360 : 0 }
}
