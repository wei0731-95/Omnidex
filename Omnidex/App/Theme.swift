import SwiftUI

/// 深夜星圖冒險：深藍＋金色
enum Theme {
    static let bgTop = Color(hex: 0x090D24)
    static let bgMid = Color(hex: 0x10173D)
    static let bgBottom = Color(hex: 0x1A1248)
    static let background = Color(hex: 0x0D1230)
    static let surface = Color(hex: 0x161D46)
    static let surfaceRaised = Color(hex: 0x1E2759)
    static let border = Color(hex: 0x2F3A78)
    static let gold = Color(hex: 0xF2B84B)
    static let goldLight = Color(hex: 0xFFDF95)
    static let goldDeep = Color(hex: 0xC3801B)
    static let textPrimary = Color(hex: 0xEEF0FA)
    static let textSecondary = Color(hex: 0xA4ABC8)
    static let textTertiary = Color(hex: 0x6C7499)
    static let success = Color(hex: 0x5FD6A0)
    static let danger = Color(hex: 0xFF6B6B)
    static let ink = Color(hex: 0x0B1026)

    static let goldGradient = LinearGradient(
        colors: [goldLight, gold, goldDeep],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let cardGradient = LinearGradient(
        colors: [Color(hex: 0x1C2558).opacity(0.92), Color(hex: 0x121941).opacity(0.92)],
        startPoint: .top,
        endPoint: .bottom
    )
}

/// 字體：源泉圓體（標題）、jf 粉圓（介面）、霞鶩文楷（敘事）
enum AppFont {
    static func display(_ size: CGFloat, relativeTo style: Font.TextStyle = .largeTitle) -> Font {
        .custom("GenSenRounded2TW-H", size: size, relativeTo: style)
    }

    static func title(_ size: CGFloat, relativeTo style: Font.TextStyle = .headline) -> Font {
        .custom("GenSenRounded2TW-B", size: size, relativeTo: style)
    }

    static func ui(_ size: CGFloat, relativeTo style: Font.TextStyle = .body) -> Font {
        .custom("Huninn-Regular", size: size, relativeTo: style)
    }

    static func story(_ size: CGFloat, relativeTo style: Font.TextStyle = .body) -> Font {
        .custom("LXGWWenKaiTC-Medium", size: size, relativeTo: style)
    }

    /// 數字用 SF Rounded，等寬數字比較整齊
    static func number(_ size: CGFloat, weight: Font.Weight = .heavy) -> Font {
        .system(size: size, weight: weight, design: .rounded).monospacedDigit()
    }
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}

extension View {
    /// sheet 用的深藍星夜背景（取代系統預設的灰色材質）
    func themedSheetBackground() -> some View {
        presentationBackground {
            ZStack {
                Rectangle().fill(.ultraThinMaterial)
                LinearGradient(
                    colors: [Theme.background.opacity(0.94), Theme.bgBottom.opacity(0.97)],
                    startPoint: .top, endPoint: .bottom
                )
            }
        }
    }
}
