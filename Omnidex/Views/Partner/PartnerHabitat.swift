import SwiftUI

/// 現在的天色（照手機時間）
enum DayPhase: CaseIterable {
    case morning, day, dusk, night

    static func current(hour: Int = Calendar.current.component(.hour, from: .now)) -> DayPhase {
        switch hour {
        case 5..<10: .morning
        case 10..<16: .day
        case 16..<19: .dusk
        default: .night
        }
    }

    /// 天空由上到下。整體壓在深色系，才跟 App 其他畫面搭得起來。
    var sky: [Color] {
        switch self {
        case .morning: [Color(hex: 0x27407F), Color(hex: 0x6C7FC4), Color(hex: 0xF3B79B)]
        case .day: [Color(hex: 0x1E4C93), Color(hex: 0x3F86C9), Color(hex: 0x9CCFE8)]
        case .dusk: [Color(hex: 0x2A1F63), Color(hex: 0x8A3F86), Color(hex: 0xF08A5D)]
        case .night: [Color(hex: 0x070B22), Color(hex: 0x141C4E), Color(hex: 0x33296F)]
        }
    }

    var orb: Color {
        switch self {
        case .morning: Color(hex: 0xFFE3B0)
        case .day: Color(hex: 0xFFF6D6)
        case .dusk: Color(hex: 0xFFC27A)
        case .night: Color(hex: 0xDCE6FF)
        }
    }

    /// 太陽或月亮的位置（0…1）
    var orbPoint: UnitPoint {
        switch self {
        case .morning: UnitPoint(x: 0.2, y: 0.32)
        case .day: UnitPoint(x: 0.56, y: 0.21)
        case .dusk: UnitPoint(x: 0.8, y: 0.36)
        case .night: UnitPoint(x: 0.55, y: 0.21)
        }
    }
}

/// 夥伴住的地方：天色跟著時間，地形和植物跟著元素。全部用程式畫，不需要圖檔。
struct PartnerHabitat: View {
    let element: Element
    let seed: String
    var phase = DayPhase.current()
    /// 手指拖曳時的視差（-1…1）
    var pan: CGFloat = 0
    var showsParticles = true
    /// 地平線的高度（0 是最上面）
    var horizon: CGFloat = 0.58

    @State private var drift = false

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            ZStack {
                LinearGradient(colors: phase.sky, startPoint: .top, endPoint: UnitPoint(x: 0.5, y: horizon + 0.08))
                LinearGradient(colors: [.clear, element.color.opacity(0.35)], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: horizon + 0.1))

                if phase == .night {
                    stars(size: size).offset(x: pan * 4)
                }
                orb(size: size).offset(x: pan * 6)
                clouds(size: size)

                HillShape(base: horizon - 0.09, amplitude: 0.05, waves: 1.6, shift: 0.3)
                    .fill(hill(0.42))
                    .offset(x: pan * 10)
                HillShape(base: horizon - 0.02, amplitude: 0.035, waves: 2.3, shift: 1.7)
                    .fill(hill(0.68))
                    .offset(x: pan * 18)
                HabitatProps(element: element, seed: seed, horizon: horizon, isFront: false)
                    .offset(x: pan * 18)
                HillShape(base: horizon + 0.06, amplitude: 0.02, waves: 1.2, shift: 0.9)
                    .fill(LinearGradient(
                        colors: [element.deepColor.mix(with: element.color, by: 0.28), element.deepColor.mix(with: Theme.bgTop, by: 0.55), Theme.bgTop],
                        startPoint: UnitPoint(x: 0.5, y: horizon), endPoint: .bottom
                    ))
                    .offset(x: pan * 26)
                HabitatProps(element: element, seed: seed, horizon: horizon, isFront: true)
                    .offset(x: pan * 30)

                if showsParticles { ElementParticles(element: element).opacity(0.85) }
            }
            .frame(width: size.width, height: size.height)
        }
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear {
            guard !Motion.isReduced else { return }
            withAnimation(.linear(duration: 46).repeatForever(autoreverses: true)) { drift = true }
        }
    }

    private func hill(_ depth: Double) -> LinearGradient {
        let far = phase.sky[1].mix(with: element.deepColor, by: depth)
        return LinearGradient(colors: [far.mix(with: element.color, by: 0.12), far.mix(with: Theme.bgTop, by: 0.35)],
                              startPoint: UnitPoint(x: 0.5, y: horizon - 0.15), endPoint: UnitPoint(x: 0.5, y: horizon + 0.25))
    }

    private func stars(size: CGSize) -> some View {
        Canvas { context, size in
            var rng = SeededGenerator(seed: 77)
            for _ in 0..<70 {
                let x = Double.random(in: 0...1, using: &rng) * size.width
                let y = Double.random(in: 0...Double(horizon - 0.08), using: &rng) * size.height
                let r = Double.random(in: 0.5...1.7, using: &rng)
                context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r * 2, height: r * 2)),
                             with: .color(.white.opacity(Double.random(in: 0.3...0.95, using: &rng))))
            }
        }
    }

    private func orb(size: CGSize) -> some View {
        let d = size.width * 0.17
        return ZStack {
            Circle()
                .fill(RadialGradient(colors: [phase.orb.opacity(phase == .night ? 0.26 : 0.55), .clear], center: .center, startRadius: d * 0.3, endRadius: d * 1.9))
                .frame(width: d * 3.8, height: d * 3.8)
            if phase == .night {
                // 弦月：從圓形挖掉一塊，暗面只留一點點微光，天空和星星照樣看得到
                Circle().fill(phase.orb.opacity(0.07)).frame(width: d, height: d)
                Circle()
                    .subtracting(Circle().scale(0.9).offset(x: d * 0.25, y: -d * 0.1))
                    .fill(LinearGradient(colors: [.white, phase.orb], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: d, height: d)
                    .shadow(color: phase.orb.opacity(0.7), radius: d * 0.12)
            } else {
                Circle().fill(phase.orb).frame(width: d, height: d)
            }
        }
        .position(x: size.width * phase.orbPoint.x, y: size.height * phase.orbPoint.y)
    }

    private func clouds(size: CGSize) -> some View {
        let tint: Color = phase == .night ? Color(hex: 0x8C97D6) : .white
        return ZStack {
            CloudShape().fill(tint.opacity(phase == .night ? 0.13 : 0.4))
                .frame(width: size.width * 0.42, height: size.width * 0.13)
                .position(x: size.width * (drift ? 0.62 : 0.22), y: size.height * 0.2)
            CloudShape().fill(tint.opacity(phase == .night ? 0.1 : 0.3))
                .frame(width: size.width * 0.3, height: size.width * 0.09)
                .position(x: size.width * (drift ? 0.3 : 0.84), y: size.height * 0.31)
        }
    }
}

/// 起伏的山丘
private struct HillShape: Shape {
    var base: CGFloat
    var amplitude: CGFloat
    var waves: CGFloat
    var shift: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        // 兩側多畫一點，拖曳視差時才不會露出邊
        let left = rect.minX - 40, right = rect.maxX + 40
        path.move(to: CGPoint(x: left, y: rect.maxY))
        for step in 0...40 {
            let t = CGFloat(step) / 40
            let x = left + (right - left) * t
            let y = rect.height * (base - amplitude * sin((t * waves + shift) * .pi) - amplitude * 0.4 * sin((t * waves * 2.7 + shift) * .pi))
            path.addLine(to: CGPoint(x: x, y: y))
        }
        path.addLine(to: CGPoint(x: right, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

private struct CloudShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let h = rect.height, w = rect.width
        path.addRoundedRect(in: CGRect(x: rect.minX, y: rect.minY + h * 0.5, width: w, height: h * 0.5), cornerSize: CGSize(width: h * 0.25, height: h * 0.25))
        path.addEllipse(in: CGRect(x: rect.minX + w * 0.16, y: rect.minY + h * 0.18, width: w * 0.34, height: h * 0.75))
        path.addEllipse(in: CGRect(x: rect.minX + w * 0.4, y: rect.minY, width: w * 0.4, height: h * 0.95))
        return path
    }
}

/// 每種元素的地面擺設：石燈、水塘、水晶、長草、花田、發光蘑菇
private struct HabitatProps: View {
    let element: Element
    let seed: String
    let horizon: CGFloat
    /// 前景的比較大，放在兩側，不擋住中間的物靈
    let isFront: Bool

    var body: some View {
        Canvas { context, size in
            var rng = SeededGenerator(seed: StableHash.of(seed + (isFront ? "front" : "back")))
            let count = isFront ? 9 : 7
            for index in 0..<count {
                let t = (Double(index) + Double.random(in: 0.2...0.8, using: &rng)) / Double(count)
                // 前景避開中間
                if isFront && t > 0.27 && t < 0.73 { continue }
                let x = t * size.width
                let jitter = Double.random(in: 0...1, using: &rng)
                let y = size.height * (isFront ? horizon + 0.075 + 0.075 * jitter : horizon + 0.012 + 0.02 * jitter)
                let scale = (isFront ? 0.85 + 0.5 * jitter : 0.34 + 0.16 * jitter) * size.width / 393
                draw(in: context, at: CGPoint(x: x, y: y), scale: scale, rng: &rng)
            }
        }
    }

    private func glow(_ context: GraphicsContext, _ center: CGPoint, _ radius: CGFloat, _ color: Color, _ opacity: Double) {
        context.fill(Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)),
                     with: .radialGradient(Gradient(colors: [color.opacity(opacity), color.opacity(0)]), center: center, startRadius: 0, endRadius: radius))
    }

    private func draw(in context: GraphicsContext, at p: CGPoint, scale s: CGFloat, rng: inout SeededGenerator) {
        let dark = element.deepColor.mix(with: Theme.bgTop, by: isFront ? 0.55 : 0.35)
        let lit = element.color.mix(with: .white, by: 0.35)
        switch element {
        case .fire:
            // 石燈籠
            let body = CGRect(x: p.x - 9 * s, y: p.y - 34 * s, width: 18 * s, height: 16 * s)
            context.fill(Path(CGRect(x: p.x - 4 * s, y: p.y - 18 * s, width: 8 * s, height: 18 * s)), with: .color(dark))
            context.fill(Path(roundedRect: body, cornerRadius: 3 * s), with: .color(dark))
            var roof = Path()
            roof.move(to: CGPoint(x: p.x - 15 * s, y: p.y - 34 * s))
            roof.addQuadCurve(to: CGPoint(x: p.x + 15 * s, y: p.y - 34 * s), control: CGPoint(x: p.x, y: p.y - 54 * s))
            roof.closeSubpath()
            context.fill(roof, with: .color(dark.mix(with: .black, by: 0.2)))
            let window = CGPoint(x: p.x, y: p.y - 26 * s)
            glow(context, window, 34 * s, element.color, 0.6)
            context.fill(Path(roundedRect: body.insetBy(dx: 4 * s, dy: 4 * s), cornerRadius: 2 * s), with: .color(Color(hex: 0xFFE2A8)))
        case .water:
            // 荷葉與漣漪
            for ring in 1...2 {
                let w = 26 * s * CGFloat(ring), h = 7 * s * CGFloat(ring)
                context.stroke(Path(ellipseIn: CGRect(x: p.x - w, y: p.y - h, width: w * 2, height: h * 2)), with: .color(lit.opacity(0.35 / Double(ring))), lineWidth: 1.2)
            }
            context.fill(Path(ellipseIn: CGRect(x: p.x - 17 * s, y: p.y - 5 * s, width: 34 * s, height: 10 * s)), with: .color(Element.wind.color.mix(with: dark, by: 0.45)))
            for petal in 0..<5 {
                let a = -Double.pi * (0.15 + 0.7 * Double(petal) / 4)
                var leaf = Path()
                let tip = CGPoint(x: p.x + cos(a) * 13 * s, y: p.y - 3 * s + sin(a) * 15 * s)
                leaf.move(to: CGPoint(x: p.x, y: p.y - 3 * s))
                leaf.addQuadCurve(to: tip, control: CGPoint(x: p.x + cos(a - 0.5) * 10 * s, y: p.y - 3 * s + sin(a - 0.5) * 11 * s))
                leaf.addQuadCurve(to: CGPoint(x: p.x, y: p.y - 3 * s), control: CGPoint(x: p.x + cos(a + 0.5) * 10 * s, y: p.y - 3 * s + sin(a + 0.5) * 11 * s))
                context.fill(leaf, with: .color(Color(hex: 0xFFD3E6).opacity(0.9)))
            }
        case .thunder:
            // 水晶簇
            for k in 0..<3 {
                let lean = CGFloat(k - 1) * 9 * s
                let height = (k == 1 ? 44 : 27) * s
                let w = (k == 1 ? 9 : 7) * s
                let tip = CGPoint(x: p.x + lean * 1.7, y: p.y - height)
                var left = Path()
                left.move(to: tip)
                left.addLine(to: CGPoint(x: p.x + lean - w, y: p.y - height * 0.55))
                left.addLine(to: CGPoint(x: p.x + lean * 0.6 - w * 0.6, y: p.y))
                left.addLine(to: CGPoint(x: p.x + lean * 0.6 + w * 0.2, y: p.y))
                left.closeSubpath()
                var right = Path()
                right.move(to: tip)
                right.addLine(to: CGPoint(x: p.x + lean + w, y: p.y - height * 0.5))
                right.addLine(to: CGPoint(x: p.x + lean * 0.6 + w * 0.8, y: p.y))
                right.addLine(to: CGPoint(x: p.x + lean * 0.6 + w * 0.2, y: p.y))
                right.closeSubpath()
                context.fill(left, with: .color(lit.opacity(0.95)))
                context.fill(right, with: .color(element.color.mix(with: dark, by: 0.45)))
            }
            glow(context, CGPoint(x: p.x, y: p.y - 20 * s), 40 * s, element.color, 0.4)
        case .wind:
            // 長草與蒲公英
            for blade in 0..<6 {
                let bend = Double.random(in: 6...20, using: &rng) * s
                let height = Double.random(in: 24...46, using: &rng) * s
                let x0 = p.x + CGFloat(blade - 3) * 5 * s
                var path = Path()
                path.move(to: CGPoint(x: x0, y: p.y))
                path.addQuadCurve(to: CGPoint(x: x0 + bend, y: p.y - height), control: CGPoint(x: x0, y: p.y - height * 0.6))
                context.stroke(path, with: .color((blade % 2 == 0 ? element.color : lit).mix(with: dark, by: isFront ? 0.4 : 0.3)), style: StrokeStyle(lineWidth: 2.6 * s, lineCap: .round))
                if blade == 2 {
                    glow(context, CGPoint(x: x0 + bend, y: p.y - height), 10 * s, .white, 0.95)
                }
            }
        case .light:
            // 發亮的小花
            for flower in 0..<3 {
                let x0 = p.x + CGFloat(flower - 1) * 15 * s
                let height = Double.random(in: 16...32, using: &rng) * s
                let head = CGPoint(x: x0 + 3 * s, y: p.y - height)
                var stem = Path()
                stem.move(to: CGPoint(x: x0, y: p.y))
                stem.addQuadCurve(to: head, control: CGPoint(x: x0 - 3 * s, y: p.y - height * 0.5))
                context.stroke(stem, with: .color(Element.wind.color.mix(with: dark, by: 0.55)), lineWidth: 2 * s)
                glow(context, head, 20 * s, element.color, 0.55)
                for petal in 0..<5 {
                    let a = Double(petal) / 5 * .pi * 2
                    let c = CGPoint(x: head.x + cos(a) * 4.6 * s, y: head.y + sin(a) * 4.6 * s)
                    context.fill(Path(ellipseIn: CGRect(x: c.x - 3.6 * s, y: c.y - 3.6 * s, width: 7.2 * s, height: 7.2 * s)), with: .color(Color(hex: 0xFFF4D0)))
                }
                context.fill(Path(ellipseIn: CGRect(x: head.x - 3 * s, y: head.y - 3 * s, width: 6 * s, height: 6 * s)), with: .color(Theme.gold))
            }
        case .dark:
            // 發光蘑菇
            for mushroom in 0..<2 {
                let k: CGFloat = mushroom == 0 ? 1 : 0.62
                let x0 = p.x + (mushroom == 0 ? 0 : 17 * s)
                let top = CGPoint(x: x0, y: p.y - 26 * s * k)
                context.fill(Path(roundedRect: CGRect(x: x0 - 4 * s * k, y: top.y, width: 8 * s * k, height: 26 * s * k), cornerRadius: 3 * s), with: .color(lit.mix(with: dark, by: 0.45)))
                glow(context, top, 36 * s * k, element.color, 0.55)
                var cap = Path()
                cap.move(to: CGPoint(x: x0 - 18 * s * k, y: top.y + 3 * s))
                cap.addQuadCurve(to: CGPoint(x: x0 + 18 * s * k, y: top.y + 3 * s), control: CGPoint(x: x0, y: top.y - 32 * s * k))
                cap.closeSubpath()
                context.fill(cap, with: .linearGradient(Gradient(colors: [lit, element.color.mix(with: dark, by: 0.35)]), startPoint: CGPoint(x: x0, y: top.y - 16 * s), endPoint: CGPoint(x: x0, y: top.y + 3 * s)))
                for dot in 0..<3 {
                    let c = CGPoint(x: x0 + CGFloat(dot - 1) * 7 * s * k, y: top.y - (dot == 1 ? 9 : 4) * s * k)
                    context.fill(Path(ellipseIn: CGRect(x: c.x - 1.8 * s, y: c.y - 1.8 * s, width: 3.6 * s, height: 3.6 * s)), with: .color(.white.opacity(0.75)))
                }
            }
        }
    }
}
