import SwiftUI

// MARK: - 經驗糖果圖示（程式繪製）

/// 包裝紙兩端打結的糖果
struct CandyIcon: View {
    var size: CGFloat = 20

    var body: some View {
        ZStack {
            CandyWrapper()
                .fill(LinearGradient(colors: [Color(hex: 0xFFC6E4), Color(hex: 0xE07BC0)], startPoint: .top, endPoint: .bottom))
                .frame(width: size * 1.75, height: size * 0.72)
            Circle()
                .fill(RadialGradient(
                    colors: [Color(hex: 0xFFE6F3), Color(hex: 0xFF8FC8), Color(hex: 0xB45CE0)],
                    center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: size * 0.6
                ))
                .frame(width: size, height: size)
            // 糖果上的漩渦條紋
            Circle()
                .trim(from: 0.05, to: 0.38)
                .stroke(Color.white.opacity(0.75), style: StrokeStyle(lineWidth: size * 0.1, lineCap: .round))
                .frame(width: size * 0.58, height: size * 0.58)
                .rotationEffect(.degrees(-20))
            Circle()
                .trim(from: 0.55, to: 0.85)
                .stroke(Color.white.opacity(0.45), style: StrokeStyle(lineWidth: size * 0.08, lineCap: .round))
                .frame(width: size * 0.58, height: size * 0.58)
                .rotationEffect(.degrees(-20))
        }
        .frame(width: size * 1.75, height: size)
        .shadow(color: Color(hex: 0xFF8FC8).opacity(0.45), radius: size * 0.25)
        .accessibilityHidden(true)
    }
}

private struct CandyWrapper: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let mid = rect.midY
        let knot = rect.width * 0.3
        // 左邊的蝴蝶結
        path.move(to: CGPoint(x: rect.minX + knot, y: mid))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.maxY), control: CGPoint(x: rect.minX + rect.width * 0.08, y: mid))
        path.closeSubpath()
        // 右邊
        path.move(to: CGPoint(x: rect.maxX - knot, y: mid))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.maxY), control: CGPoint(x: rect.maxX - rect.width * 0.08, y: mid))
        path.closeSubpath()
        return path
    }
}

/// 「糖果 ×3」這種小標籤
struct CandyCount: View {
    var count: Int
    var size: CGFloat = 16

    var body: some View {
        HStack(spacing: 4) {
            CandyIcon(size: size)
            Text(verbatim: "×\(count)")
                .font(AppFont.number(size * 0.9))
                .foregroundStyle(Color(hex: 0xFFB3DA))
        }
    }
}

// MARK: - 成就徽章

extension AchievementTier {
    var name: LocalizedStringResource {
        switch self {
        case .bronze: "銅牌"
        case .silver: "銀牌"
        case .gold: "金牌"
        }
    }

    var colors: [Color] {
        switch self {
        case .bronze: [Color(hex: 0xF6C08E), Color(hex: 0xB0642A), Color(hex: 0xE59B5E), Color(hex: 0x8E4A1C)]
        case .silver: [Color(hex: 0xFFFFFF), Color(hex: 0x9AA3BF), Color(hex: 0xE3E7F3), Color(hex: 0x7C86A6)]
        case .gold: [Color(hex: 0xFFF1B8), Color(hex: 0xF2B84B), Color(hex: 0xFFE08A), Color(hex: 0xB8741A)]
        }
    }

    var glow: Color {
        switch self {
        case .bronze: Color(hex: 0xE59B5E)
        case .silver: Color(hex: 0xC9D2EE)
        case .gold: Theme.gold
        }
    }
}

struct Hexagon: Shape {
    func path(in rect: CGRect) -> Path {
        let r = min(rect.width, rect.height) / 2
        let c = CGPoint(x: rect.midX, y: rect.midY)
        var path = Path()
        for i in 0..<6 {
            let angle = Double(i) * .pi / 3 - .pi / 2
            let point = CGPoint(x: c.x + r * cos(angle), y: c.y + r * sin(angle))
            if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        return path
    }
}

/// 六角形的金屬徽章。未解鎖時是暗色，外框顯示進度。
struct AchievementMedal: View {
    let achievement: Achievement
    var unlocked: Bool
    var progress: Double = 0
    var size: CGFloat = 64

    var body: some View {
        let tier = achievement.tier
        ZStack {
            if unlocked {
                Hexagon()
                    .fill(AngularGradient(colors: tier.colors + [tier.colors[0]], center: .center))
                    .shadow(color: tier.glow.opacity(0.55), radius: size * 0.16)
                Hexagon()
                    .fill(LinearGradient(colors: [Theme.surfaceRaised, Theme.ink], startPoint: .top, endPoint: .bottom))
                    .padding(size * 0.09)
                Hexagon()
                    .strokeBorderCompat(Color.white.opacity(0.18), lineWidth: 1)
                    .padding(size * 0.09)
                Image(systemName: achievement.symbol)
                    .font(.system(size: size * 0.34, weight: .bold))
                    .foregroundStyle(LinearGradient(colors: [tier.colors[0], tier.colors[1]], startPoint: .top, endPoint: .bottom))
                    .shadow(color: tier.glow.opacity(0.6), radius: 4)
                // 左上角的反光
                Hexagon()
                    .fill(LinearGradient(colors: [.white.opacity(0.28), .clear], startPoint: .topLeading, endPoint: UnitPoint(x: 0.55, y: 0.5)))
                    .padding(size * 0.09)
                    .allowsHitTesting(false)
            } else {
                Hexagon()
                    .fill(Theme.surface.opacity(0.9))
                Hexagon()
                    .stroke(Theme.border, lineWidth: max(1.5, size * 0.04))
                if progress > 0 {
                    Hexagon()
                        .trim(from: 0, to: progress)
                        .stroke(tier.glow.opacity(0.85), style: StrokeStyle(lineWidth: max(1.5, size * 0.05), lineCap: .round))
                }
                Image(systemName: achievement.symbol)
                    .font(.system(size: size * 0.3, weight: .bold))
                    .foregroundStyle(Theme.textTertiary.opacity(0.7))
                Image(systemName: "lock.fill")
                    .font(.system(size: size * 0.14, weight: .bold))
                    .foregroundStyle(Theme.textSecondary)
                    .padding(size * 0.05)
                    .background(Circle().fill(Theme.bgTop))
                    .offset(x: size * 0.27, y: size * 0.27)
            }
        }
        .frame(width: size, height: size * 1.06)
        .accessibilityElement()
        .accessibilityLabel(Text(achievement.title))
        .accessibilityValue(unlocked ? Text("已解鎖") : Text("未解鎖"))
    }
}

private extension Shape {
    /// 往內縮半個線寬再描邊，線條不會超出形狀
    func strokeBorderCompat(_ color: Color, lineWidth: CGFloat) -> some View {
        self.stroke(color, lineWidth: lineWidth).padding(lineWidth / 2)
    }
}
