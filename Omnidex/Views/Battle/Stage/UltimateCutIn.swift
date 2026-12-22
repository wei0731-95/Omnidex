import SwiftUI

/// 必殺演出：斜切的橫幅滑進來，後面是元素背景和速度線，物靈放大登場，招式名砸下來。
struct UltimateCutInView: View {
    let cut: UltimateCut
    @State private var entered = false
    @State private var drift = false
    @State private var stamped = false

    private var fromLeft: Bool { cut.side == .player }
    private var element: Element { cut.fighter.element }

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let height = min(300, proxy.size.height * 0.36)
            ZStack {
                banner(width: width, height: height)
                    .offset(x: entered ? 0 : (fromLeft ? -width * 1.3 : width * 1.3))

                MonsterArtView(combatant: cut.fighter)
                    .scaleEffect(x: fromLeft ? -1 : 1)
                    .frame(width: height * 1.12, height: height * 1.12)
                    .shadow(color: element.color, radius: 26)
                    .offset(x: entered ? (fromLeft ? -width * 0.2 : width * 0.2) + (drift ? (fromLeft ? 16 : -16) : 0) : (fromLeft ? -width : width), y: -8)

                VStack(alignment: fromLeft ? .trailing : .leading, spacing: 2) {
                    Text("必殺技")
                        .font(AppFont.title(15))
                        .tracking(6)
                        .foregroundStyle(Theme.ink)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 3)
                        .background(Theme.goldGradient)
                    Text(cut.name)
                        .font(AppFont.display(42))
                        .foregroundStyle(LinearGradient(colors: [.white, element.color.mix(with: .white, by: 0.4)], startPoint: .top, endPoint: .bottom))
                        .battleOutline(width: 2.6)
                        .shadow(color: element.color, radius: 16)
                        .multilineTextAlignment(fromLeft ? .trailing : .leading)
                        .lineLimit(1)
                        .minimumScaleFactor(0.4)
                }
                .frame(width: width * 0.76, alignment: fromLeft ? .trailing : .leading)
                .rotationEffect(.degrees(-7))
                .scaleEffect(stamped ? 1 : 2.2)
                .opacity(stamped ? 1 : 0)
                .offset(x: fromLeft ? width * 0.05 : -width * 0.05, y: height * 0.3)
            }
            .frame(width: width, height: proxy.size.height)
        }
        .ignoresSafeArea()
        .accessibilityElement()
        .accessibilityLabel(Text("必殺技 \(cut.name)"))
        .onAppear {
            withAnimation(.spring(duration: 0.3, bounce: 0.18)) { entered = true }
            withAnimation(.linear(duration: 1.4)) { drift = true }
            withAnimation(.spring(duration: 0.26, bounce: 0.35).delay(0.24)) { stamped = true }
        }
    }

    private func banner(width: CGFloat, height: CGFloat) -> some View {
        ZStack {
            if let image = UIImage(named: "cutin_\(element.rawValue)") {
                // 圖的亮部在左邊；對手的物靈站右邊，整張翻過來
                Image(uiImage: image).resizable().scaledToFill()
                    .frame(width: width + 80, height: height)
                    .scaleEffect(x: fromLeft ? 1 : -1)
                Color.black.opacity(0.15)
            } else {
                LinearGradient(colors: [element.deepColor, element.color.mix(with: .black, by: 0.25), element.deepColor], startPoint: .leading, endPoint: .trailing)
            }
            if !EffectsMode.shared.isReduced {
                TimelineView(.animation) { timeline in
                    let time = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 600)
                    Rectangle()
                        .fill(.black)
                        .colorEffect(ShaderLibrary.speedLines(
                            .float2(width + 80, height), .float(time), .color(element.color.mix(with: .white, by: 0.3)), .float(fromLeft ? -1 : 1)
                        ))
                        .blendMode(.plusLighter)
                        .opacity(0.75)
                }
            }
        }
        .frame(width: width + 80, height: height)
        .clipped()
        .overlay(alignment: .top) { edge }
        .overlay(alignment: .bottom) { edge }
        .rotationEffect(.degrees(-7))
        .shadow(color: element.color.opacity(0.8), radius: 24)
    }

    private var edge: some View {
        LinearGradient(colors: [element.color, .white, element.color], startPoint: .leading, endPoint: .trailing)
            .frame(height: 4)
    }
}
