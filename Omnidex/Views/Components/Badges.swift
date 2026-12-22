import SwiftUI

/// 稀有度徽章：金屬漸層膠囊，傳說會有流光
struct RarityBadge: View {
    let rarity: Rarity
    var isShiny = false
    var size: CGFloat = 12
    @State private var shine = false

    var body: some View {
        HStack(spacing: 3) {
            if isShiny { Image(systemName: "sparkles").font(.system(size: size - 1, weight: .bold)) }
            Text(rarity.displayName)
                .font(AppFont.title(size))
        }
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, size * 0.75)
        .padding(.vertical, size * 0.28)
        .background {
            Capsule()
                .fill(LinearGradient(colors: rarity.gradientColors, startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay {
                    if rarity >= .epic {
                        GeometryReader { proxy in
                            LinearGradient(colors: [.clear, .white.opacity(0.75), .clear], startPoint: .leading, endPoint: .trailing)
                                .frame(width: proxy.size.width * 0.5)
                                .offset(x: shine ? proxy.size.width * 1.2 : -proxy.size.width * 0.7)
                        }
                        .mask(Capsule())
                    }
                }
                .shadow(color: rarity.color.opacity(0.5), radius: 6)
        }
        .onAppear {
            guard rarity >= .epic, !EffectsMode.shared.isReduced else { return }
            withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: false).delay(0.8)) { shine = true }
        }
    }
}

/// 元素標籤：圖示＋名稱
struct ElementChip: View {
    let element: Element
    var compact = false

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: element.symbol)
                .font(.system(size: compact ? 10 : 12, weight: .bold))
            Text(element.displayName)
                .font(AppFont.title(compact ? 12 : 14))
        }
        .foregroundStyle(element.color)
        .padding(.horizontal, compact ? 8 : 11)
        .padding(.vertical, compact ? 3 : 5)
        .background(Capsule().fill(element.color.opacity(0.16)))
        .overlay(Capsule().strokeBorder(element.color.opacity(0.35), lineWidth: 1))
    }
}

/// 材質標籤
struct MaterialChip: View {
    let material: Material
    var compact = false

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: material.symbol)
                .font(.system(size: compact ? 10 : 11, weight: .semibold))
            Text(material.displayName)
                .font(AppFont.title(compact ? 12 : 14))
        }
        .foregroundStyle(Theme.textPrimary.opacity(0.9))
        .padding(.horizontal, compact ? 8 : 11)
        .padding(.vertical, compact ? 3 : 5)
        .background(Capsule().fill(Color.white.opacity(0.08)))
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
    }
}

/// 元素圓點
struct ElementDot: View {
    let element: Element
    var size: CGFloat = 8
    var body: some View {
        Circle()
            .fill(element.color)
            .frame(width: size, height: size)
            .shadow(color: element.color.opacity(0.8), radius: size / 2)
    }
}

/// 等級徽章
struct LevelBadge: View {
    let level: Int
    var body: some View {
        Text(verbatim: "Lv \(level)")
            .font(.system(size: 11, weight: .heavy, design: .rounded))
            .foregroundStyle(Theme.textPrimary)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule().fill(Color.black.opacity(0.45)))
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5))
    }
}

/// 進化階段的小星星
struct EvolutionStars: View {
    let stage: Int
    var body: some View {
        HStack(spacing: 1) {
            ForEach(0..<3, id: \.self) { index in
                Image(systemName: index <= stage ? "star.fill" : "star")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(index <= stage ? Theme.gold : Theme.textTertiary)
            }
        }
    }
}

/// 頭像圓圈（訓練家、好友、NPC）
struct InitialAvatar: View {
    let text: String
    var color: Color = Theme.gold
    var size: CGFloat = 52
    var imageName: String?

    /// 訓練家的頭像：8 款探險家小動物，依帳號固定分配，自己和好友看到的是同一款
    static func trainerImage(for uid: String?) -> String {
        "trainer_\(StableHash.of(uid ?? "offline") % 8 + 1)"
    }

    var body: some View {
        ZStack {
            Circle().fill(LinearGradient(colors: [color.opacity(0.95), color.opacity(0.6)], startPoint: .topLeading, endPoint: .bottomTrailing))
            if let imageName, let image = UIImage(named: imageName) {
                Image(uiImage: image).resizable().scaledToFill().clipShape(Circle())
            } else {
                Text(String(text.prefix(1)))
                    .font(AppFont.display(size * 0.42))
                    .foregroundStyle(Theme.ink.opacity(0.85))
            }
        }
        .frame(width: size, height: size)
        .overlay(Circle().strokeBorder(Color.white.opacity(0.35), lineWidth: 1.5))
        .shadow(color: color.opacity(0.35), radius: 8, y: 3)
    }
}

extension Color {
    /// 依照字串穩定挑一個元素色（好友頭像用）
    static func avatar(for key: String) -> Color {
        Element.allCases[Int(StableHash.of(key) % UInt64(Element.allCases.count))].color
    }
}

/// 萬物博士的頭像：有 Gemini 圖就用圖，否則用程式畫的
struct DoctorAvatar: View {
    var size: CGFloat = 48
    var ring = true

    var body: some View {
        ZStack {
            if let image = UIImage(named: "doctor_avatar") {
                RadialGradient(colors: [Color(hex: 0x4A3A9E), Color(hex: 0x1B1650)], center: .init(x: 0.5, y: 0.35), startRadius: 0, endRadius: size * 0.7)
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                LinearGradient(colors: [Color(hex: 0x6C4FD8), Color(hex: 0x2B1D6B)], startPoint: .topLeading, endPoint: .bottomTrailing)
                // 白鬍子博士：眼鏡＋鬍子
                VStack(spacing: size * 0.02) {
                    Image(systemName: "eyeglasses")
                        .font(.system(size: size * 0.42, weight: .bold))
                        .foregroundStyle(Theme.goldLight)
                    Capsule()
                        .fill(.white.opacity(0.9))
                        .frame(width: size * 0.36, height: size * 0.1)
                }
                .offset(y: size * 0.04)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay {
            if ring { Circle().strokeBorder(Theme.goldGradient, lineWidth: max(1.5, size * 0.045)) }
        }
        .shadow(color: Theme.gold.opacity(0.35), radius: size * 0.15)
    }
}

/// 博士的對話泡泡
struct DoctorBubble: View {
    var text: String
    var typewriter = true
    var avatarSize: CGFloat = 46

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            DoctorAvatar(size: avatarSize)
            VStack(alignment: .leading, spacing: 4) {
                Text("萬物博士")
                    .font(AppFont.title(13))
                    .foregroundStyle(Theme.gold)
                Group {
                    if typewriter {
                        TypewriterText(text: text, font: AppFont.story(16))
                    } else {
                        Text(text).font(AppFont.story(16))
                    }
                }
                .foregroundStyle(Theme.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .background {
                UnevenRoundedRectangle(topLeadingRadius: 4, bottomLeadingRadius: 18, bottomTrailingRadius: 18, topTrailingRadius: 18, style: .continuous)
                    .fill(Theme.surface.opacity(0.92))
                    .overlay(
                        UnevenRoundedRectangle(topLeadingRadius: 4, bottomLeadingRadius: 18, bottomTrailingRadius: 18, topTrailingRadius: 18, style: .continuous)
                            .strokeBorder(Theme.gold.opacity(0.35), lineWidth: 1)
                    )
            }
        }
    }
}
