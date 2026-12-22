import SwiftUI
import Pow

/// 開場：萬物博士 3 頁介紹
struct OnboardingView: View {
    @Environment(AppModel.self) private var app
    @State private var pageID: Int? = 0
    private var page: Int { pageID ?? 0 }

    private struct Page {
        var image: String
        var title: LocalizedStringResource
        var line: LocalizedStringResource
    }

    private let pages: [Page] = [
        Page(image: "onboarding_1", title: "萬物皆有靈",
             line: "你好！我是萬物博士。在這個世界裡，每一樣東西都住著一隻「物靈」，只是你還沒發現牠們。"),
        Page(image: "onboarding_2", title: "拍下來，喚醒牠",
             line: "拿起相機拍下身邊的東西——拖鞋、馬克杯、路邊的盆栽。我會替牠鑑定屬性與稀有度，深夜和雨天還有加成喔！"),
        Page(image: "onboarding_3", title: "培養、對戰、交換",
             line: "完成每日任務、和朋友交換卡片、組隊對戰，讓你的物靈越來越強。準備好開始冒險了嗎？"),
    ]

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                if page < pages.count - 1 {
                    Button("略過") { finish() }
                        .font(AppFont.title(15))
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            .frame(height: 44)
            .padding(.horizontal, 24)

            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) {
                    ForEach(pages.indices, id: \.self) { index in
                        illustration(index)
                            .padding(.horizontal, 24)
                            .containerRelativeFrame(.horizontal)
                            .id(index)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $pageID)
            .scrollIndicators(.hidden)
            .frame(maxHeight: .infinity)
            .padding(.bottom, 14)

            VStack(alignment: .leading, spacing: 16) {
                // 固定高度，換頁時插圖不會跟著文字長短跳動
                VStack(alignment: .leading, spacing: 14) {
                    Text(pages[page].title)
                        .font(AppFont.display(32))
                        .foregroundStyle(Theme.goldGradient)
                        .id(page)
                        .transition(.movingParts.blur.combined(with: .opacity))
                    DoctorBubble(text: String(localized: pages[page].line))
                        .id("line-\(page)")
                }
                .frame(minHeight: 236, alignment: .top)

                HStack(spacing: 8) {
                    ForEach(pages.indices, id: \.self) { index in
                        Capsule()
                            .fill(index == page ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(Color.white.opacity(0.2)))
                            .frame(width: index == page ? 26 : 8, height: 8)
                    }
                }
                .frame(maxWidth: .infinity)
                .animation(.spring(duration: 0.35), value: page)

                Button {
                    if page < pages.count - 1 {
                        Haptics.tap()
                        withAnimation(.spring(duration: 0.45)) { pageID = page + 1 }
                    } else {
                        finish()
                    }
                } label: {
                    Text(page < pages.count - 1 ? "下一步" : "開始冒險")
                }
                .buttonStyle(GoldButtonStyle())
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 20)
            .animation(.spring(duration: 0.4), value: page)
        }
    }

    private func finish() {
        Haptics.success()
        SoundFX.shared.play(.rareReveal)
        app.finishOnboarding()
    }

    @ViewBuilder
    private func illustration(_ index: Int) -> some View {
        let name = pages[index].image
        ZStack {
            if let image = UIImage(named: name) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .clipped()
                    .allowsHitTesting(false)
            } else {
                fallback(index)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .strokeBorder(LinearGradient(colors: [Theme.goldLight.opacity(0.7), Theme.border.opacity(0.3), Theme.gold.opacity(0.4)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.5)
        )
        .shadow(color: Theme.gold.opacity(0.18), radius: 24, y: 10)
        .padding(.vertical, 8)
    }

    /// 沒有 Gemini 插圖時的程式繪製版本
    @ViewBuilder
    private func fallback(_ index: Int) -> some View {
        ZStack {
            LinearGradient(colors: [Color(hex: 0x241A63), Color(hex: 0x0E1335)], startPoint: .top, endPoint: .bottom)
            switch index {
            case 0:
                MagicCircle(color: Theme.gold, speed: 0.4)
                    .frame(width: 280, height: 280)
                    .opacity(0.6)
                ElementParticles(element: .light)
                SpiritGlyph(element: .light, material: .glassCeramic, seed: "onboard-a")
                    .frame(width: 150, height: 150)
                SpiritGlyph(element: .fire, material: .food, seed: "onboard-b")
                    .frame(width: 80, height: 80)
                    .offset(x: -110, y: 90)
                SpiritGlyph(element: .water, material: .plastic, seed: "onboard-c")
                    .frame(width: 70, height: 70)
                    .offset(x: 115, y: 70)
            case 1:
                ElementStage(element: .wind, showsParticles: true)
                Viewfinder()
                    .frame(width: 240, height: 240)
                SpiritGlyph(element: .wind, material: .fabric, seed: "onboard-slipper")
                    .frame(width: 150, height: 150)
                Image(systemName: "camera.aperture")
                    .font(.system(size: 34, weight: .semibold))
                    .foregroundStyle(Theme.goldGradient)
                    .offset(x: 105, y: -120)
            default:
                LightRays(color: Theme.goldLight)
                    .opacity(0.4)
                HStack(spacing: 30) {
                    SpiritGlyph(element: .thunder, material: .electronic, seed: "onboard-d")
                        .frame(width: 120, height: 120)
                    Text(verbatim: "VS")
                        .font(.system(size: 36, weight: .black, design: .rounded).italic())
                        .foregroundStyle(Theme.goldGradient)
                    SpiritGlyph(element: .dark, material: .metal, seed: "onboard-e")
                        .frame(width: 120, height: 120)
                }
            }
        }
    }
}
