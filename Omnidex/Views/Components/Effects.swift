import SwiftUI
import Vortex

/// 魔法陣：多層旋轉的符文圈（鑑定、進化用）
///
/// 每一層只畫一次，再用旋轉動畫轉動；以前每一格都重畫整個 Canvas（含陰影），很吃效能。
struct MagicCircle: View {
    var color: Color = Theme.gold
    var speed: Double = 1
    var glyphs = ["✦", "◇", "✧", "△", "○", "☆", "◈", "✶"]
    @State private var spin = false

    var body: some View {
        ZStack {
            // 固定的圓圈
            Canvas { context, size in
                let (center, radius) = Self.geometry(size)
                context.addFilter(.shadow(color: color.opacity(0.8), radius: 6))
                func ring(_ r: CGFloat, width: CGFloat, dash: [CGFloat] = [], opacity: Double) {
                    var path = Path()
                    path.addEllipse(in: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
                    context.stroke(path, with: .color(color.opacity(opacity)), style: StrokeStyle(lineWidth: width, dash: dash))
                }
                ring(radius * 0.98, width: 1.5, opacity: 0.9)
                ring(radius * 0.9, width: 1, dash: [3, 7], opacity: 0.7)
                ring(radius * 0.62, width: 1.2, opacity: 0.6)
                ring(radius * 0.36, width: 1, dash: [2, 4], opacity: 0.6)
            }
            // 刻度（逆時針，慢）
            Canvas { context, size in
                let (center, radius) = Self.geometry(size)
                for i in 0..<48 {
                    let a = Double(i) / 48 * .pi * 2
                    let r1 = radius * 0.9, r2 = radius * (i % 4 == 0 ? 0.84 : 0.87)
                    var tick = Path()
                    tick.move(to: CGPoint(x: center.x + cos(a) * r1, y: center.y + sin(a) * r1))
                    tick.addLine(to: CGPoint(x: center.x + cos(a) * r2, y: center.y + sin(a) * r2))
                    context.stroke(tick, with: .color(color.opacity(0.6)), lineWidth: 1)
                }
            }
            .spinning(spin, period: period(0.2), clockwise: false)
            // 六芒星（逆時針）
            Canvas { context, size in
                let (center, radius) = Self.geometry(size)
                context.addFilter(.shadow(color: color.opacity(0.8), radius: 6))
                var star = Path()
                for k in 0..<2 {
                    for i in 0..<3 {
                        let a = Double(k) * .pi / 3 + Double(i) * .pi * 2 / 3
                        let p = CGPoint(x: center.x + cos(a) * radius * 0.6, y: center.y + sin(a) * radius * 0.6)
                        if i == 0 { star.move(to: p) } else { star.addLine(to: p) }
                    }
                    star.closeSubpath()
                }
                context.stroke(star, with: .color(color.opacity(0.55)), lineWidth: 1.2)
            }
            .spinning(spin, period: period(0.5), clockwise: false)
            // 外圈符文（順時針）
            Canvas { context, size in
                let (center, radius) = Self.geometry(size)
                context.addFilter(.shadow(color: color.opacity(0.8), radius: 6))
                for (index, glyph) in glyphs.enumerated() {
                    let a = Double(index) / Double(glyphs.count) * .pi * 2
                    let p = CGPoint(x: center.x + cos(a) * radius * 0.78, y: center.y + sin(a) * radius * 0.78)
                    context.draw(Text(glyph).font(.system(size: radius * 0.11, weight: .bold)).foregroundStyle(color), at: p)
                }
            }
            .spinning(spin, period: period(0.35), clockwise: true)
        }
        .allowsHitTesting(false)
        .onAppear { spin = true }
    }

    /// 以前的轉速是「弧度／秒 × speed」，換成轉一圈要幾秒
    private func period(_ radiansPerSecond: Double) -> Double {
        (2 * .pi) / max(0.01, radiansPerSecond * speed)
    }

    private static func geometry(_ size: CGSize) -> (CGPoint, CGFloat) {
        (CGPoint(x: size.width / 2, y: size.height / 2), min(size.width, size.height) / 2)
    }
}

private extension View {
    /// 用線性重複動畫一直轉（只改變旋轉角度，不重畫內容）
    func spinning(_ isOn: Bool, period: Double, clockwise: Bool) -> some View {
        rotationEffect(.degrees(isOn ? (clockwise ? 360 : -360) : 0))
            .animation(.linear(duration: period).repeatForever(autoreverses: false), value: isOn)
    }
}

/// 傳說登場用的旋轉光芒（畫一次，整張旋轉）
struct LightRays: View {
    var color: Color = Theme.goldLight
    var count = 14
    @State private var spin = false

    var body: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let length = max(size.width, size.height)
            for i in 0..<count {
                let a = Double(i) / Double(count) * .pi * 2
                let spread = 0.07
                var path = Path()
                path.move(to: center)
                path.addLine(to: CGPoint(x: center.x + cos(a - spread) * length, y: center.y + sin(a - spread) * length))
                path.addLine(to: CGPoint(x: center.x + cos(a + spread) * length, y: center.y + sin(a + spread) * length))
                path.closeSubpath()
                context.fill(path, with: .radialGradient(
                    Gradient(colors: [color.opacity(0.55), color.opacity(0)]),
                    center: center, startRadius: 0, endRadius: length * 0.6
                ))
            }
        }
        .spinning(spin, period: 2 * .pi / 0.15, clockwise: true)
        .blendMode(.plusLighter)
        .allowsHitTesting(false)
        .onAppear { spin = true }
    }
}

/// 往中心匯聚的光粒子（鑑定、進化）
struct ConvergeParticles: View {
    var color: Color = Theme.gold
    var birthRate: Double = 40

    var body: some View {
        VortexView(system) {
            Circle()
                .fill(RadialGradient(colors: [.white, .white.opacity(0.6), .clear], center: .center, startRadius: 0, endRadius: 6))
                .frame(width: 12)
                .blendMode(.plusLighter)
                .tag("circle")
        }
        .allowsHitTesting(false)
    }

    private var system: VortexSystem {
        let resolved = UIColor(color)
        var r: CGFloat = 1, g: CGFloat = 1, b: CGFloat = 1, a: CGFloat = 1
        resolved.getRed(&r, green: &g, blue: &b, alpha: &a)
        return VortexSystem(
            tags: ["circle"],
            shape: .ring(radius: 0.5),
            birthRate: birthRate,
            lifespan: 1.4,
            speed: 0.02,
            angleRange: .degrees(360),
            attractionCenter: [0.5, 0.5],
            attractionStrength: 3.2,
            dampingFactor: 4,
            colors: .ramp(.init(red: r, green: g, blue: b, opacity: 0), .init(red: r, green: g, blue: b), .init(red: 1, green: 1, blue: 1)),
            size: 0.4,
            sizeVariation: 0.3,
            sizeMultiplierAtDeath: 0.2
        )
    }
}

/// 爆發星塵（揭曉、命中）
///
/// 粒子系統只在爆發後的兩秒內存在；平常不掛在畫面上，才不會整場對戰都在每秒重畫 60 次空白畫布。
struct BurstParticles: View {
    var color: Color = Theme.gold
    var trigger: Int
    @State private var activeBurst: Int?

    var body: some View {
        ZStack {
            if let activeBurst {
                BurstEmitter(color: color).id(activeBurst)
            }
        }
        .allowsHitTesting(false)
        .onChange(of: trigger) {
            let id = trigger
            activeBurst = id
            Task {
                try? await Task.sleep(for: .seconds(2))
                if activeBurst == id { activeBurst = nil }
            }
        }
    }
}

private struct BurstEmitter: View {
    @State private var system: VortexSystem

    init(color: Color) {
        let resolved = UIColor(color)
        var r: CGFloat = 1, g: CGFloat = 1, b: CGFloat = 1, a: CGFloat = 1
        resolved.getRed(&r, green: &g, blue: &b, alpha: &a)
        _system = State(initialValue: VortexSystem(
            tags: ["sparkle", "circle"],
            // 一出現就在第一兩格內噴完 70 顆，之後不再產生
            birthRate: 5000,
            emissionLimit: 70,
            lifespan: 1.4,
            speed: 1.1,
            speedVariation: 0.6,
            angleRange: .degrees(360),
            acceleration: [0, 0.6],
            dampingFactor: 3,
            angularSpeedVariation: [0, 0, 6],
            colors: .ramp(.init(red: 1, green: 1, blue: 1), .init(red: r, green: g, blue: b), .init(red: r, green: g, blue: b, opacity: 0)),
            size: 0.6,
            sizeVariation: 0.4,
            sizeMultiplierAtDeath: 0.1
        ))
    }

    var body: some View {
        VortexView(system) {
            Image(systemName: "sparkle")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(.white)
                .blendMode(.plusLighter)
                .tag("sparkle")
            Circle()
                .fill(.white)
                .frame(width: 8)
                .blendMode(.plusLighter)
                .tag("circle")
        }
    }
}

/// 一閃即逝的全螢幕白光
struct FlashOverlay: View {
    var trigger: Int
    var color: Color = .white
    @State private var opacity: Double = 0

    var body: some View {
        color
            .opacity(opacity)
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .onChange(of: trigger) {
                opacity = 1
                withAnimation(.easeOut(duration: 0.9)) { opacity = 0 }
            }
    }
}

/// 呼吸光暈
struct GlowPulse: View {
    var color: Color
    @State private var on = false

    var body: some View {
        Circle()
            .fill(RadialGradient(colors: [color.opacity(0.6), color.opacity(0)], center: .center, startRadius: 0, endRadius: 140))
            .scaleEffect(on ? 1.12 : 0.9)
            .opacity(on ? 1 : 0.6)
            .onAppear {
                withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) { on = true }
            }
            .allowsHitTesting(false)
    }
}

/// 給畫面用的輕量物靈資料（避免直接拿已刪除的 SwiftData 物件）
struct MonsterPreview: Identifiable, Hashable {
    var id: String
    var name: String
    var element: Element
    var material: Material
    var rarity: Rarity
    var level: Int
    var power: Int
    var stats: MonsterStats
    var image: UIImage?
    var isCutout: Bool

    init(_ monster: Monster) {
        id = monster.monsterID
        name = monster.name
        element = monster.element
        material = monster.material
        rarity = monster.rarity
        level = monster.level
        power = monster.power
        stats = monster.stats
        let entry = ImageStore.display(for: monster, size: .tile)
        image = entry.image
        isCutout = entry.isCutout
    }

    static func == (lhs: MonsterPreview, rhs: MonsterPreview) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

extension MonsterArtView {
    init(preview: MonsterPreview, floating: Bool = false) {
        self.init(image: preview.image, isCutout: preview.isCutout, element: preview.element, material: preview.material, seed: preview.id, floating: floating)
    }
}
