import SwiftUI
import Pow

// MARK: - 玻璃卡片

struct GlassCard: ViewModifier {
    var cornerRadius: CGFloat = 22
    var borderColors: [Color] = [Color.white.opacity(0.16), Theme.border.opacity(0.6), Color.white.opacity(0.05)]
    var lineWidth: CGFloat = 1
    var fill: AnyShapeStyle = AnyShapeStyle(Theme.cardGradient)

    func body(content: Content) -> some View {
        content
            .background {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(fill)
                    .overlay(alignment: .top) {
                        // 上緣的細光，讓卡片有厚度
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .fill(LinearGradient(colors: [.white.opacity(0.07), .clear], startPoint: .top, endPoint: .center))
                    }
                    .shadow(color: .black.opacity(0.35), radius: 14, y: 8)
            }
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(LinearGradient(colors: borderColors, startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: lineWidth)
            }
    }
}

extension View {
    func glassCard(cornerRadius: CGFloat = 22, border: [Color]? = nil, lineWidth: CGFloat = 1) -> some View {
        modifier(GlassCard(
            cornerRadius: cornerRadius,
            borderColors: border ?? [Color.white.opacity(0.16), Theme.border.opacity(0.6), Color.white.opacity(0.05)],
            lineWidth: lineWidth
        ))
    }

    /// 陰影畫在底下一塊不會變的圓角矩形上，而不是整張卡片。
    /// 卡片裡有動畫（箔光、漂浮、粒子）時，整張卡的陰影每一格都要重算；這樣只算一次。
    func cardShadow(cornerRadius: CGFloat, color: Color, radius: CGFloat, y: CGFloat = 0) -> some View {
        background {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(Theme.bgTop)
                .shadow(color: color, radius: radius, y: y)
        }
    }

    /// 讓 NavigationStack／ScrollView 透出底下的星空
    func clearNavigationBackground() -> some View {
        self
            .scrollContentBackground(.hidden)
            .containerBackground(.clear, for: .navigation)
            .toolbarBackground(.hidden, for: .navigationBar)
    }
}

// MARK: - 按鈕

/// 主要按鈕：金色漸層、內光、按下會縮
struct GoldButtonStyle: ButtonStyle {
    var height: CGFloat = 54
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(AppFont.title(17))
            .foregroundStyle(Theme.ink)
            .frame(maxWidth: .infinity, minHeight: height)
            .background {
                Capsule()
                    .fill(Theme.goldGradient)
                    .overlay(alignment: .top) {
                        Capsule()
                            .fill(LinearGradient(colors: [.white.opacity(0.55), .clear], startPoint: .top, endPoint: .center))
                            .padding(2)
                            .mask(Capsule().padding(2))
                    }
                    .overlay(Capsule().strokeBorder(Theme.goldLight.opacity(0.8), lineWidth: 1))
                    .shadow(color: Theme.gold.opacity(configuration.isPressed ? 0.2 : 0.45), radius: configuration.isPressed ? 6 : 16, y: 6)
            }
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .opacity(isEnabled ? 1 : 0.45)
            .animation(.spring(duration: 0.25, bounce: 0.4), value: configuration.isPressed)
    }
}

/// 次要按鈕：深色玻璃＋描邊
struct GhostButtonStyle: ButtonStyle {
    var height: CGFloat = 54
    var tint: Color = Theme.textPrimary

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(AppFont.title(17))
            .foregroundStyle(tint)
            .frame(maxWidth: .infinity, minHeight: height)
            .background {
                Capsule()
                    .fill(Theme.surface.opacity(0.85))
                    .overlay(Capsule().strokeBorder(LinearGradient(colors: [.white.opacity(0.25), Theme.border], startPoint: .top, endPoint: .bottom), lineWidth: 1))
            }
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(duration: 0.25, bounce: 0.4), value: configuration.isPressed)
    }
}

/// 小型膠囊按鈕（例如「挑戰」）
struct PillButtonStyle: ButtonStyle {
    var tint: Color = Theme.gold
    var filled = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(AppFont.title(15))
            .foregroundStyle(filled ? Theme.ink : tint)
            .padding(.horizontal, 18)
            .frame(height: 38)
            .background {
                if filled {
                    Capsule().fill(Theme.goldGradient)
                } else {
                    Capsule().fill(tint.opacity(0.08))
                        .overlay(Capsule().strokeBorder(tint.opacity(0.85), lineWidth: 1.5))
                }
            }
            .scaleEffect(configuration.isPressed ? 0.93 : 1)
            .animation(.spring(duration: 0.2, bounce: 0.5), value: configuration.isPressed)
    }
}

/// 任何東西按下去都有回彈
struct PressableStyle: ButtonStyle {
    var scale: CGFloat = 0.96
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .brightness(configuration.isPressed ? 0.04 : 0)
            .animation(.spring(duration: 0.25, bounce: 0.35), value: configuration.isPressed)
    }
}

/// 圓形圖示按鈕
struct CircleIconButton: View {
    var systemName: String
    var size: CGFloat = 44
    var action: () -> Void

    var body: some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            Image(systemName: systemName)
                .font(.system(size: size * 0.38, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
                .frame(width: size, height: size)
                .background(Circle().fill(Theme.surface.opacity(0.9)))
                .overlay(Circle().strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
        }
        .buttonStyle(PressableStyle(scale: 0.9))
    }
}

// MARK: - 標題

struct ScreenHeader<Trailing: View>: View {
    var eyebrow: String?
    var title: String
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 2) {
                if let eyebrow {
                    Text(eyebrow)
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                        .tracking(4)
                        .foregroundStyle(Theme.goldGradient)
                }
                Text(title)
                    .font(AppFont.display(34))
                    .foregroundStyle(
                        LinearGradient(colors: [.white, Color(hex: 0xD8DCF5)], startPoint: .top, endPoint: .bottom)
                    )
                    .shadow(color: Theme.gold.opacity(0.18), radius: 12)
            }
            Spacer()
            trailing()
        }
    }
}

struct SectionTitle<Trailing: View>: View {
    var title: String
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(AppFont.title(19))
                .foregroundStyle(Theme.textPrimary)
            Spacer()
            trailing()
        }
    }
}

extension SectionTitle where Trailing == EmptyView {
    init(title: String) {
        self.title = title
        self.trailing = { EmptyView() }
    }
}

// MARK: - 提示 Toast

struct ToastView: View {
    let toast: ToastMessage

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: toast.icon)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(toast.tint)
                .frame(width: 38, height: 38)
                .background(Circle().fill(toast.tint.opacity(0.16)))
            VStack(alignment: .leading, spacing: 2) {
                Text(toast.title).font(AppFont.title(15)).foregroundStyle(Theme.textPrimary)
                if let message = toast.message {
                    Text(message).font(AppFont.ui(13)).foregroundStyle(Theme.textSecondary).lineLimit(2)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Theme.surface.opacity(0.7)))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(toast.tint.opacity(0.5), lineWidth: 1))
                .shadow(color: toast.tint.opacity(0.25), radius: 18, y: 8)
        }
        .padding(.horizontal, 16)
    }
}

// MARK: - 打字機文字（博士台詞用）

struct TypewriterText: View {
    let text: String
    var font: Font = AppFont.story(17)
    var speed: Double = 0.035
    @State private var visibleCount = 0

    var body: some View {
        ZStack(alignment: .topLeading) {
            Text(text).font(font).opacity(0)   // 先佔好高度，避免跳動
            Text(String(text.prefix(visibleCount))).font(font)
        }
        .task(id: text) {
            visibleCount = 0
            for index in 0...text.count {
                visibleCount = index
                try? await Task.sleep(for: .seconds(speed))
            }
        }
    }
}
