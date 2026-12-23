import SwiftUI
import UIKit

/// 全 App 共用的深夜星空背景：漸層 + 星雲 + 會閃爍的星星 + 漂浮光點
struct StarfieldBackground: View {
    var accent: Color = Theme.gold
    var showsMotes = true
    @State private var start = Date.now

    var body: some View {
        ZStack {
            LinearGradient(colors: [Theme.bgTop, Theme.bgMid, Theme.bgBottom], startPoint: .top, endPoint: .bottom)

            MeshGradient(
                width: 3, height: 3,
                points: [
                    [0, 0], [0.5, 0], [1, 0],
                    [0, 0.5], [0.62, 0.42], [1, 0.5],
                    [0, 1], [0.5, 1], [1, 1],
                ],
                colors: [
                    .clear, Color(hex: 0x2A2A7A).opacity(0.35), .clear,
                    Color(hex: 0x3B1E6E).opacity(0.28), .clear, Color(hex: 0x123A6A).opacity(0.3),
                    .clear, Color(hex: 0x4A2470).opacity(0.25), .clear,
                ]
            )
            .blendMode(.screen)

            // 星星閃爍很慢，12 fps 就夠，省電
            // 省電模式時星星停住不閃
            TimelineView(.animation(minimumInterval: 1 / 12, paused: EffectsMode.shared.isReduced)) { timeline in
                let time = timeline.date.timeIntervalSince(start)
                GeometryReader { proxy in
                    Rectangle()
                        .fill(.black)
                        .colorEffect(ShaderLibrary.starfield(.float2(proxy.size), .float(time), .float(0.42)))
                        .blendMode(.plusLighter)
                }
            }
            .opacity(0.85)

            if showsMotes && !EffectsMode.shared.isReduced {
                AmbientMotes()
                    .opacity(0.5)
            }

            RadialGradient(colors: [accent.opacity(0.10), .clear], center: .top, startRadius: 0, endRadius: 420)
                .blendMode(.plusLighter)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

/// 緩慢往上飄的金色光點。
///
/// 用 Core Animation 的粒子（CAEmitterLayer）：動畫在系統的繪製程序裡跑，不佔主執行緒。
/// 以前用 SwiftUI Canvas 每秒重畫 60 次，每個分頁的背景都在吃 CPU，捲動時容易掉格。
struct AmbientMotes: UIViewRepresentable {
    func makeUIView(context: Context) -> MotesView { MotesView() }
    func updateUIView(_ uiView: MotesView, context: Context) {}

    final class MotesView: UIView {
        private let emitter = CAEmitterLayer()

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            backgroundColor = .clear
            emitter.emitterShape = .line
            emitter.renderMode = .additive
            emitter.emitterCells = [Self.makeCell()]
            layer.addSublayer(emitter)
        }

        required init?(coder: NSCoder) { fatalError() }

        override func layoutSubviews() {
            super.layoutSubviews()
            emitter.frame = bounds
            // 從畫面下緣外面冒出來，往上飄
            emitter.emitterPosition = CGPoint(x: bounds.midX, y: bounds.maxY + 12)
            emitter.emitterSize = CGSize(width: bounds.width, height: 1)
        }

        private static func makeCell() -> CAEmitterCell {
            let cell = CAEmitterCell()
            cell.contents = dot
            cell.birthRate = 3
            cell.lifetime = 14
            cell.lifetimeRange = 2
            cell.velocity = 38
            cell.velocityRange = 18
            cell.emissionLongitude = -.pi / 2
            cell.emissionRange = .pi / 6
            cell.scale = 0.42
            cell.scaleRange = 0.25
            cell.scaleSpeed = -0.02
            // 金色慢慢變成淡藍，同時淡出
            cell.color = UIColor(red: 1, green: 0.85, blue: 0.5, alpha: 0.85).cgColor
            cell.redSpeed = -0.3 / 14
            cell.greenSpeed = -0.05 / 14
            cell.blueSpeed = 0.5 / 14
            cell.alphaSpeed = -0.85 / 14
            return cell
        }

        /// 柔邊圓點
        private static let dot: CGImage? = {
            let size = CGSize(width: 24, height: 24)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
                let colors = [UIColor.white.cgColor, UIColor.white.withAlphaComponent(0.35).cgColor, UIColor.white.withAlphaComponent(0).cgColor] as CFArray
                guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.35, 1]) else { return }
                context.cgContext.drawRadialGradient(
                    gradient, startCenter: CGPoint(x: 12, y: 12), startRadius: 0,
                    endCenter: CGPoint(x: 12, y: 12), endRadius: 12, options: []
                )
            }
            return image.cgImage
        }()
    }
}

/// 有 Gemini 背景圖就用圖，沒有就用星空
struct SceneBackdrop: View {
    var imageName: String
    var dim: Double = 0.35

    var body: some View {
        ZStack {
            if let image = UIImage(named: imageName) {
                GeometryReader { proxy in
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: proxy.size.width, height: proxy.size.height)
                        .clipped()
                        .allowsHitTesting(false)
                }
                .ignoresSafeArea()
                LinearGradient(
                    colors: [Theme.bgTop.opacity(dim + 0.25), Theme.bgTop.opacity(dim), Theme.bgTop.opacity(dim + 0.45)],
                    startPoint: .top, endPoint: .bottom
                )
                .ignoresSafeArea()
            } else {
                // 背景圖整張蓋住畫面，只有沒圖的時候才需要畫星空
                StarfieldBackground(showsMotes: false)
            }
        }
        .allowsHitTesting(false)
    }
}

/// 卡片的全息箔光（Metal 著色器）
struct HoloFoil: ViewModifier {
    var tilt: CGSize
    var strength: Double
    var isActive: Bool
    /// 大卡用：中間淡、邊緣亮，不蓋掉物靈的顏色和文字
    var keepsCenterClear = false
    @State private var start = Date.now

    func body(content: Content) -> some View {
        content.overlay {
            if isActive {
                // 省電模式：箔光停在同一個角度，傾斜卡片時仍會變化
                TimelineView(.animation(minimumInterval: 1 / 30, paused: EffectsMode.shared.isReduced)) { timeline in
                    let time = timeline.date.timeIntervalSince(start)
                    GeometryReader { proxy in
                        Rectangle()
                            .fill(.black)
                            .colorEffect(ShaderLibrary.holoFoil(
                                .float2(proxy.size),
                                .float2(Float(tilt.width), Float(tilt.height)),
                                .float(time),
                                .float(strength)
                            ))
                    }
                }
                .mask {
                    if keepsCenterClear {
                        // 手指傾斜卡片時，整張卡才亮起來
                        let lift = min(1, abs(tilt.width) + abs(tilt.height))
                        Rectangle().fill(EllipticalGradient(
                            stops: [
                                .init(color: .black.opacity(0.22 + 0.5 * lift), location: 0),
                                .init(color: .black.opacity(0.3 + 0.5 * lift), location: 0.62),
                                .init(color: .black, location: 1),
                            ],
                            center: .center, startRadiusFraction: 0, endRadiusFraction: 0.72
                        ))
                    } else {
                        Rectangle()
                    }
                }
                .blendMode(.plusLighter)
                .allowsHitTesting(false)
            }
        }
    }
}

extension View {
    func holoFoil(tilt: CGSize = .zero, strength: Double = 0.6, isActive: Bool = true, keepsCenterClear: Bool = false) -> some View {
        modifier(HoloFoil(tilt: tilt, strength: strength, isActive: isActive, keepsCenterClear: keepsCenterClear))
    }
}
