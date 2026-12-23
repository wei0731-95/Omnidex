import SwiftUI

/// 橫幅底圖：把直式插畫裁出一段，捲動時圖片走得比卡片慢，看起來有深度
struct ArtBanner: View {
    var image: String
    /// 圖片放大幾倍（以橫幅寬度為準）
    var zoom: CGFloat = 1
    /// 圖片的哪一段放在橫幅正中間（0 是最上面）
    var focusY: CGFloat = 0.5
    /// 圖片水平中心落在橫幅的哪裡
    var anchorX: CGFloat = 0.5
    var tint: Color

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width * zoom
            let height = width * 1344 / 768
            let moves = !Motion.isReduced
            Image(image)
                .resizable()
                .frame(width: width, height: height)
                // 圖片比橫幅窄時左緣淡出，不會露出一條直線
                .mask {
                    LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.38)], startPoint: .leading, endPoint: .trailing)
                }
                .visualEffect { content, geometry in
                    let distance = geometry.frame(in: .scrollView(axis: .vertical)).midY - 420
                    return content.offset(y: moves ? max(-34, min(34, -distance * 0.09)) : 0)
                }
                .position(x: proxy.size.width * anchorX, y: proxy.size.height / 2 + height * (0.5 - focusY))
        }
        .overlay {
            LinearGradient(
                stops: [
                    .init(color: Theme.bgTop.opacity(0.94), location: 0),
                    .init(color: Theme.bgTop.opacity(0.7), location: 0.42),
                    .init(color: Theme.bgTop.opacity(0.05), location: 0.8),
                ],
                startPoint: .leading, endPoint: .trailing
            )
        }
        .overlay { LinearGradient(colors: [tint.opacity(0.22), .clear], startPoint: .bottomTrailing, endPoint: .topLeading) }
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

extension View {
    /// 橫幅卡的圓角、描邊和陰影
    func bannerFrame(_ colors: [Color], glow: Color) -> some View {
        clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.3))
            .cardShadow(cornerRadius: 24, color: glow.opacity(0.25), radius: 14, y: 7)
            // 插圖比卡片大，VoiceOver 的範圍要跟著卡片，不然會蓋住上下的內容
            .contentShape([.interaction, .accessibility], RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}
