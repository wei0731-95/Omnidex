import SwiftUI
import Vortex

/// 物靈的圖：插圖 > 內建素材 > 去背照片（加元素光暈）> 程式繪製的物靈
struct MonsterArtView: View {
    var image: UIImage?
    var isCutout = false
    var element: Element
    var material: Material
    var seed: String
    var floating = false
    /// 進化階段（0 起算）：進化過背後會有進化光環
    var stage = 0

    @State private var bob = false

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .modifier(SoftEdges(isOn: isOpaque(image)))
                    .shadow(color: element.color.opacity(isCutout ? 0.9 : 0.35), radius: isCutout ? 14 : 10)
                    .shadow(color: .black.opacity(0.35), radius: 6, y: 6)
            } else {
                SpiritPlaceholder(element: element, material: material, seed: seed)
            }
        }
        .background {
            if stage >= 1 { EvolutionAura(color: stage >= 2 ? Theme.gold : element.color, stage: stage) }
        }
        .offset(y: floating && bob ? -5 : 0)
        .onAppear {
            guard floating, !EffectsMode.shared.isReduced else { return }
            withAnimation(.easeInOut(duration: 2.2).repeatForever(autoreverses: true)) { bob = true }
        }
    }
}

private extension MonsterArtView {
    /// 沒有透明的圖（原照片、去背失敗的插圖）直接放會是一塊生硬的方形
    func isOpaque(_ image: UIImage) -> Bool {
        image.cgImage.map { !ImageStore.hasAlpha($0) } ?? false
    }
}

/// 把滿版圖的邊緣柔化，融進卡片的底色
private struct SoftEdges: ViewModifier {
    let isOn: Bool

    func body(content: Content) -> some View {
        if isOn {
            content.mask {
                RoundedRectangle(cornerRadius: 34, style: .continuous)
                    .padding(9)
                    .blur(radius: 8)
            }
        } else {
            content
        }
    }
}

extension MonsterArtView {
    /// `size`：格子裡的小圖用 `.tile`，不用解出整張大圖
    init(monster: Monster, floating: Bool = false, size: ImageStore.Size = .full) {
        _ = ImageRevisionSignal.shared.tick   // 插圖換了（進化、晚到）時重畫
        let entry = ImageStore.display(for: monster, size: size)
        self.init(
            image: entry.image,
            isCutout: entry.isCutout,
            element: monster.element,
            material: monster.material,
            seed: monster.monsterID,
            floating: floating,
            stage: monster.evolutionStage
        )
    }

    init(combatant: Combatant, floating: Bool = false) {
        let image = ImageStore.image(data: combatant.artData, id: combatant.id, kind: "combatant")
            ?? combatant.artAssetName.flatMap { ImageStore.asset($0, size: .full) }
        self.init(image: image, element: combatant.element, material: combatant.material, seed: combatant.id, floating: floating)
    }

    init(snapshot: MonsterSnapshot, floating: Bool = false) {
        let image = ImageStore.image(data: snapshot.thumbnailData, id: snapshot.id, kind: "snapshot", size: .tile)
            ?? snapshot.artAssetName.flatMap { ImageStore.asset($0, size: .tile) }
        self.init(image: image, element: snapshot.element, material: snapshot.material, seed: snapshot.id, floating: floating)
    }
}

/// 進化後的光環：二階是元素色光暈加一圈虛線環，三階是金色雙環反向旋轉
struct EvolutionAura: View {
    let color: Color
    let stage: Int
    @State private var spin = false

    var body: some View {
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [color.opacity(0.5), color.opacity(0.12), .clear], center: .center, startRadius: 2, endRadius: 110))
                .scaleEffect(1.15)
            Circle()
                .strokeBorder(
                    AngularGradient(colors: [color, color.opacity(0.1), color, color.opacity(0.1), color], center: .center),
                    style: StrokeStyle(lineWidth: 1.6, dash: [6, 5])
                )
                .rotationEffect(.degrees(spin ? 360 : 0))
            if stage >= 2 {
                Circle()
                    .strokeBorder(color.opacity(0.55), style: StrokeStyle(lineWidth: 1, dash: [2, 7]))
                    .padding(-10)
                    .rotationEffect(.degrees(spin ? -360 : 0))
            }
        }
        .padding(4)
        .aspectRatio(1, contentMode: .fit)
        .allowsHitTesting(false)
        .onAppear {
            guard !EffectsMode.shared.isReduced else { return }
            withAnimation(.linear(duration: 18).repeatForever(autoreverses: false)) { spin = true }
        }
    }
}

/// 插圖區的底：元素色徑向漸層 + 元素紋章浮水印 + 地面光圈
struct ElementStage: View {
    let element: Element
    var showsParticles = false
    var intensity: Double = 1

    var body: some View {
        // 裝飾都放在 overlay：不參與排版，窄的格子（例如隊伍三格）也不會被撐寬
        LinearGradient(colors: [element.deepColor, Theme.bgMid], startPoint: .top, endPoint: .bottom)
            .overlay {
                RadialGradient(colors: [element.color.opacity(0.45 * intensity), .clear], center: .center, startRadius: 4, endRadius: 160)
            }
            .overlay {
                Image(systemName: element.symbol)
                    .font(.system(size: 120, weight: .black))
                    .foregroundStyle(element.color.opacity(0.07))
                    .rotationEffect(.degrees(-12))
                    .offset(x: 70, y: -10)
            }
            .overlay(alignment: .bottom) {
                // 地面光圈
                Ellipse()
                    .fill(RadialGradient(colors: [element.color.opacity(0.45), .clear], center: .center, startRadius: 0, endRadius: 70))
                    .frame(maxWidth: 160)
                    .frame(height: 26)
                    .padding(.horizontal, 8)
                    .padding(.bottom, 8)
            }
            .overlay {
                if showsParticles {
                    ElementParticles(element: element)
                }
            }
    }
}

/// 元素粒子（Vortex）
struct ElementParticles: View {
    let element: Element

    var body: some View {
        if EffectsMode.shared.isReduced {
            Color.clear.allowsHitTesting(false)
        } else {
            particles
        }
    }

    private var particles: some View {
        // 背景氣氛粒子 30 fps 就夠；用柔邊圓點取代即時模糊
        VortexView(system, targetFrameRate: 30) {
            Circle()
                .fill(RadialGradient(colors: [.white, .white.opacity(0.5), .clear], center: .center, startRadius: 0, endRadius: 7))
                .frame(width: 14)
                .blendMode(.plusLighter)
                .tag("circle")
            Image(systemName: "sparkle")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(.white)
                .blendMode(.plusLighter)
                .tag("sparkle")
        }
        .allowsHitTesting(false)
    }

    private var system: VortexSystem {
        let base = VortexSystem.Color(red: rgb.0, green: rgb.1, blue: rgb.2)
        let fade = VortexSystem.Color(red: rgb.0, green: rgb.1, blue: rgb.2, opacity: 0)
        switch element {
        case .fire:
            return VortexSystem(tags: ["circle"], position: [0.5, 1], shape: .box(width: 0.8, height: 0), birthRate: 18,
                                lifespan: 2.2, speed: 0.25, speedVariation: 0.15, angle: .zero, angleRange: .degrees(25),
                                colors: .ramp(.init(red: 1, green: 0.9, blue: 0.5), base, fade), size: 0.35, sizeVariation: 0.2, sizeMultiplierAtDeath: 0.2)
        case .water:
            return VortexSystem(tags: ["circle"], position: [0.5, 1], shape: .box(width: 0.9, height: 0), birthRate: 10,
                                lifespan: 3.5, speed: 0.12, speedVariation: 0.06, angle: .zero, angleRange: .degrees(15),
                                colors: .ramp(fade, base, fade), size: 0.4, sizeVariation: 0.3, sizeMultiplierAtDeath: 1.4)
        case .thunder:
            return VortexSystem(tags: ["sparkle"], shape: .ellipse(radius: 0.45), birthRate: 8,
                                lifespan: 0.7, speed: 0, angleRange: .degrees(360), angularSpeedVariation: [0, 0, 8],
                                colors: .ramp(.init(red: 1, green: 1, blue: 1), base, fade), size: 0.7, sizeVariation: 0.4, sizeMultiplierAtDeath: 0.1)
        case .wind:
            return VortexSystem(tags: ["circle"], position: [0, 0.5], shape: .box(width: 0, height: 0.8), birthRate: 10,
                                lifespan: 2.5, speed: 0.45, speedVariation: 0.15, angle: .degrees(90), angleRange: .degrees(20),
                                colors: .ramp(fade, base, fade), size: 0.25, sizeVariation: 0.15, stretchFactor: 4)
        case .light:
            return VortexSystem(tags: ["sparkle", "circle"], shape: .ellipse(radius: 0.5), birthRate: 10,
                                lifespan: 2.4, speed: 0.04, speedVariation: 0.03, angleRange: .degrees(360),
                                colors: .ramp(fade, base, fade), size: 0.45, sizeVariation: 0.3, sizeMultiplierAtDeath: 0.3)
        case .dark:
            return VortexSystem(tags: ["circle"], position: [0.5, 0.55], shape: .ellipse(radius: 0.4), birthRate: 12,
                                lifespan: 3, speed: 0.06, speedVariation: 0.04, angle: .zero, angleRange: .degrees(360),
                                colors: .ramp(fade, base, .init(red: 0.1, green: 0, blue: 0.2, opacity: 0)), size: 0.6, sizeVariation: 0.4, sizeMultiplierAtDeath: 1.8)
        }
    }

    private var rgb: (Double, Double, Double) {
        switch element {
        case .fire: (1.0, 0.48, 0.35)
        case .water: (0.34, 0.66, 1.0)
        case .thunder: (1.0, 0.84, 0.29)
        case .wind: (0.44, 0.88, 0.69)
        case .light: (1.0, 0.91, 0.63)
        case .dark: (0.7, 0.58, 1.0)
        }
    }
}

// MARK: - 沒有插圖時的物靈

/// 每種元素有兩款通用物靈，依 ID 固定挑一款（同一隻在誰的手機上看都一樣）
struct SpiritPlaceholder: View {
    let element: Element
    let material: Material
    let seed: String

    static func assetName(element: Element, seed: String) -> String {
        "spirit_\(element.rawValue)_\(StableHash.of(seed) % 2 + 1)"
    }

    var body: some View {
        if let image = ImageStore.asset(Self.assetName(element: element, seed: seed), size: .tile) {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .shadow(color: element.color.opacity(0.35), radius: 10)
                .shadow(color: .black.opacity(0.35), radius: 6, y: 6)
        } else {
            SpiritGlyph(element: element, material: material, seed: seed)
        }
    }
}

// MARK: - 程式繪製的物靈（連素材都沒有時的備案）

struct SpiritGlyph: View {
    let element: Element
    let material: Material
    let seed: String

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            let hash = StableHash.of(seed)
            let squish = 0.92 + Double(hash % 10) / 100
            let eyeGap = 0.15 + Double((hash >> 8) % 5) / 100
            ZStack {
                // 地面影子
                Ellipse()
                    .fill(Color.black.opacity(0.3))
                    .frame(width: side * 0.55, height: side * 0.08)
                    .offset(y: side * 0.4)
                    .blur(radius: 3)

                ears(side: side)

                // 身體
                BlobShape()
                    .fill(
                        RadialGradient(
                            colors: [element.color.mix(with: .white, by: 0.35), element.color, element.color.mix(with: .black, by: 0.35)],
                            center: UnitPoint(x: 0.35, y: 0.3), startRadius: 2, endRadius: side * 0.55
                        )
                    )
                    .overlay(BlobShape().stroke(Theme.ink.opacity(0.85), lineWidth: max(2, side * 0.022)))
                    .frame(width: side * 0.68, height: side * 0.62 * squish)
                    .offset(y: side * 0.06)

                // 高光
                Ellipse()
                    .fill(Color.white.opacity(0.45))
                    .frame(width: side * 0.16, height: side * 0.08)
                    .rotationEffect(.degrees(-25))
                    .offset(x: -side * 0.17, y: -side * 0.1)

                // 材質花紋
                Image(systemName: material.symbol)
                    .font(.system(size: side * 0.11, weight: .bold))
                    .foregroundStyle(Theme.ink.opacity(0.22))
                    .offset(y: side * 0.24)

                // 眼睛
                HStack(spacing: side * eyeGap) {
                    eye(side: side)
                    eye(side: side)
                }
                .offset(y: side * 0.02)

                // 腮紅與嘴巴
                HStack(spacing: side * 0.28) {
                    Capsule().fill(Color(hex: 0xFF8FA3).opacity(0.55)).frame(width: side * 0.08, height: side * 0.04)
                    Capsule().fill(Color(hex: 0xFF8FA3).opacity(0.55)).frame(width: side * 0.08, height: side * 0.04)
                }
                .offset(y: side * 0.11)
                SmileShape()
                    .stroke(Theme.ink, style: StrokeStyle(lineWidth: max(2, side * 0.02), lineCap: .round))
                    .frame(width: side * 0.09, height: side * 0.04)
                    .offset(y: side * 0.12)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .aspectRatio(1, contentMode: .fit)
    }

    private func eye(side: CGFloat) -> some View {
        ZStack {
            Ellipse().fill(Theme.ink).frame(width: side * 0.09, height: side * 0.11)
            Circle().fill(.white).frame(width: side * 0.035).offset(x: side * 0.015, y: -side * 0.022)
        }
    }

    @ViewBuilder
    private func ears(side: CGFloat) -> some View {
        let fill = element.color.mix(with: .black, by: 0.12)
        let stroke = Theme.ink.opacity(0.85)
        let width = max(2, side * 0.022)
        switch material {
        case .metal, .electronic, .glassCeramic:
            HStack(spacing: side * 0.26) {
                Triangle().fill(fill).overlay(Triangle().stroke(stroke, lineWidth: width))
                    .frame(width: side * 0.16, height: side * 0.2).rotationEffect(.degrees(-18))
                Triangle().fill(fill).overlay(Triangle().stroke(stroke, lineWidth: width))
                    .frame(width: side * 0.16, height: side * 0.2).rotationEffect(.degrees(18))
            }
            .offset(y: -side * 0.24)
        case .plant, .food:
            HStack(spacing: side * 0.02) {
                LeafShape().fill(Element.wind.color).overlay(LeafShape().stroke(stroke, lineWidth: width))
                    .frame(width: side * 0.14, height: side * 0.2).rotationEffect(.degrees(-30))
                LeafShape().fill(Element.wind.color.mix(with: .black, by: 0.1)).overlay(LeafShape().stroke(stroke, lineWidth: width))
                    .frame(width: side * 0.14, height: side * 0.2).rotationEffect(.degrees(30))
            }
            .offset(y: -side * 0.3)
        case .fabric, .paperWood:
            HStack(spacing: side * 0.34) {
                Capsule().fill(fill).overlay(Capsule().stroke(stroke, lineWidth: width))
                    .frame(width: side * 0.12, height: side * 0.24).rotationEffect(.degrees(-35))
                Capsule().fill(fill).overlay(Capsule().stroke(stroke, lineWidth: width))
                    .frame(width: side * 0.12, height: side * 0.24).rotationEffect(.degrees(35))
            }
            .offset(y: -side * 0.17)
        case .plastic:
            HStack(spacing: side * 0.22) {
                antenna(side: side, fill: fill, stroke: stroke, width: width)
                antenna(side: side, fill: fill, stroke: stroke, width: width)
            }
            .offset(y: -side * 0.26)
        }
    }

    private func antenna(side: CGFloat, fill: Color, stroke: Color, width: CGFloat) -> some View {
        VStack(spacing: 0) {
            Circle().fill(Theme.gold).overlay(Circle().stroke(stroke, lineWidth: width)).frame(width: side * 0.08)
            Rectangle().fill(stroke).frame(width: width, height: side * 0.1)
        }
    }
}

struct BlobShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        var path = Path()
        path.move(to: CGPoint(x: w * 0.5, y: 0))
        path.addCurve(to: CGPoint(x: w, y: h * 0.58), control1: CGPoint(x: w * 0.86, y: 0), control2: CGPoint(x: w, y: h * 0.25))
        path.addCurve(to: CGPoint(x: w * 0.5, y: h), control1: CGPoint(x: w, y: h * 0.88), control2: CGPoint(x: w * 0.8, y: h))
        path.addCurve(to: CGPoint(x: 0, y: h * 0.58), control1: CGPoint(x: w * 0.2, y: h), control2: CGPoint(x: 0, y: h * 0.88))
        path.addCurve(to: CGPoint(x: w * 0.5, y: 0), control1: CGPoint(x: 0, y: h * 0.25), control2: CGPoint(x: w * 0.14, y: 0))
        path.closeSubpath()
        return path
    }
}

struct Triangle: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

struct LeafShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.addQuadCurve(to: CGPoint(x: rect.midX, y: rect.minY), control: CGPoint(x: rect.minX - rect.width * 0.2, y: rect.midY))
        path.addQuadCurve(to: CGPoint(x: rect.midX, y: rect.maxY), control: CGPoint(x: rect.maxX + rect.width * 0.2, y: rect.midY))
        return path
    }
}

struct SmileShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY), control: CGPoint(x: rect.midX, y: rect.maxY * 1.6))
        return path
    }
}
