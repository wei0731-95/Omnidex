import SwiftUI
import CoreImage.CIFilterBuiltins
import Inferno

/// 分享用的直式卡片圖（360×640pt，輸出 3 倍 = 1080×1920，適合限動）
struct ShareCardView: View {
    let monster: Monster
    let trainerName: String
    let friendCode: String
    let art: UIImage?
    let isCutout: Bool
    let qr: UIImage?

    static let size = CGSize(width: 360, height: 640)

    var body: some View {
        let element = monster.element
        let rarity = monster.rarity
        ZStack {
            LinearGradient(colors: [Theme.bgTop, Theme.bgMid, Theme.bgBottom], startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [element.color.opacity(0.35), .clear], center: UnitPoint(x: 0.5, y: 0.36), startRadius: 0, endRadius: 300)
            StaticStars(seed: monster.monsterID)

            VStack(spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(verbatim: "OMNIDEX")
                            .font(.system(size: 12, weight: .heavy, design: .rounded))
                            .tracking(4)
                            .foregroundStyle(Theme.goldGradient)
                        Text("萬物圖鑑")
                            .font(AppFont.title(13))
                            .foregroundStyle(Theme.textSecondary)
                    }
                    Spacer()
                    Text(verbatim: monster.dexNumberText)
                        .font(.system(size: 15, weight: .heavy, design: .rounded).monospacedDigit())
                        .foregroundStyle(Theme.textSecondary)
                }
                .padding(.bottom, 14)

                artFrame
                    .frame(height: 300)

                VStack(spacing: 6) {
                    HStack(spacing: 6) {
                        RarityBadge(rarity: rarity, isShiny: monster.isShiny, size: 12)
                        if monster.evolutionStage > 0 { EvolutionStars(stage: monster.evolutionStage) }
                    }
                    Text(monster.name)
                        .font(AppFont.display(30))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text(monster.species)
                        .font(AppFont.ui(14))
                        .foregroundStyle(Theme.textSecondary)
                    HStack(spacing: 6) {
                        ElementChip(element: element, compact: true)
                        MaterialChip(material: monster.material, compact: true)
                        Text(verbatim: "Lv \(monster.level)")
                            .font(AppFont.number(12, weight: .bold))
                            .foregroundStyle(Theme.ink)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(Theme.goldGradient))
                    }
                }
                .padding(.top, 14)

                statsBlock
                    .padding(.top, 14)

                Spacer(minLength: 0)
                footer
            }
            .padding(.horizontal, 24)
            .padding(.top, 26)
            .padding(.bottom, 22)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .environment(\.colorScheme, .dark)
    }

    private var artFrame: some View {
        let rarity = monster.rarity
        let shape = RoundedRectangle(cornerRadius: 26, style: .continuous)
        return ZStack {
            ElementStage(element: monster.element)
            if let art {
                Image(uiImage: art)
                    .resizable()
                    .scaledToFit()
                    .shadow(color: monster.element.color.opacity(isCutout ? 0.9 : 0.35), radius: isCutout ? 14 : 10)
                    .padding(isCutout ? 30 : 12)
            } else {
                SpiritPlaceholder(element: monster.element, material: monster.material, seed: monster.monsterID)
                    .padding(40)
            }
            // 斜向的箔光（靜態）
            LinearGradient(
                colors: [.clear, .white.opacity(rarity >= .epic ? 0.16 : 0.08), .clear, Color(hex: 0x9CF0FF).opacity(rarity >= .epic ? 0.12 : 0), .clear],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
            .blendMode(.plusLighter)
        }
        .clipShape(shape)
        .overlay(shape.strokeBorder(LinearGradient(colors: rarity.gradientColors, startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: rarity >= .epic ? 4 : 3))
        .shadow(color: rarity.color.opacity(0.45), radius: 18)
    }

    private var statsBlock: some View {
        let stats = monster.stats
        let rows: [(LocalizedStringKey, Int, Color)] = [
            ("體力", stats.hp, Theme.success), ("攻擊", stats.attack, Element.fire.color),
            ("防禦", stats.defense, Element.water.color), ("速度", stats.speed, Element.thunder.color),
        ]
        return VStack(spacing: 7) {
            HStack(spacing: 14) {
                statRow(rows[0]); statRow(rows[1])
            }
            HStack(spacing: 14) {
                statRow(rows[2]); statRow(rows[3])
            }
            HStack {
                Text("戰力").font(AppFont.ui(12)).foregroundStyle(Theme.textSecondary)
                Text(verbatim: "\(monster.power)")
                    .font(AppFont.number(16))
                    .foregroundStyle(Theme.goldGradient)
                Spacer()
                if let place = monster.placeName {
                    Label(place, systemImage: "mappin.and.ellipse")
                        .font(AppFont.ui(11))
                        .foregroundStyle(Theme.textTertiary)
                        .lineLimit(1)
                }
            }
            .padding(.top, 2)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.05)))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.white.opacity(0.08)))
    }

    private func statRow(_ row: (LocalizedStringKey, Int, Color)) -> some View {
        HStack(spacing: 6) {
            Text(row.0)
                .font(AppFont.ui(11))
                .foregroundStyle(Theme.textSecondary)
                .frame(width: 30, alignment: .leading)
            Capsule()
                .fill(Color.white.opacity(0.08))
                .overlay(alignment: .leading) {
                    GeometryReader { proxy in
                        Capsule()
                            .fill(row.2)
                            .frame(width: max(4, proxy.size.width * min(1, Double(row.1) / Double(Progression.statCap))))
                    }
                }
                .frame(height: 6)
            Text(verbatim: "\(row.1)")
                .font(AppFont.number(11, weight: .bold))
                .foregroundStyle(Theme.textPrimary)
                .frame(width: 26, alignment: .trailing)
        }
    }

    private var footer: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text("訓練家 \(trainerName)")
                    .font(AppFont.title(14))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                if !friendCode.isEmpty {
                    Text("好友碼").font(AppFont.ui(10)).foregroundStyle(Theme.textTertiary)
                    Text(verbatim: friendCode)
                        .font(.system(size: 16, weight: .heavy, design: .monospaced))
                        .foregroundStyle(Theme.goldGradient)
                        .tracking(1.5)
                } else {
                    Text("一起來捕捉身邊的物靈！").font(AppFont.ui(11)).foregroundStyle(Theme.textSecondary)
                }
            }
            Spacer(minLength: 0)
            if let qr {
                Image(uiImage: qr)
                    .interpolation(.none)
                    .resizable()
                    .frame(width: 62, height: 62)
                    .padding(5)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.white))
            }
        }
        .padding(.top, 12)
        .overlay(alignment: .top) {
            LinearGradient(colors: [.clear, Theme.gold.opacity(0.5), .clear], startPoint: .leading, endPoint: .trailing)
                .frame(height: 1)
        }
    }

    // MARK: 輸出

    /// 把卡片畫成圖片（主執行緒）
    @MainActor
    static func render(monster: Monster, trainerName: String, friendCode: String) -> UIImage? {
        let entry = ImageStore.display(for: monster, size: .full)
        let qr = friendCode.isEmpty ? nil : qrCode("omnidex://friend/\(friendCode)")
        let view = ShareCardView(monster: monster, trainerName: trainerName, friendCode: friendCode, art: entry.image, isCutout: entry.isCutout, qr: qr)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 3
        renderer.isOpaque = true
        return renderer.uiImage
    }

    private static func qrCode(_ string: String) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(string.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage,
              let cg = ImageStore.ciContext.createCGImage(output, from: output.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}

/// 不會動的星星（ImageRenderer 拍不到 TimelineView 的動畫，所以另外畫）
private struct StaticStars: View {
    let seed: String

    var body: some View {
        Canvas { context, size in
            var rng = SeededGenerator(seed: StableHash.of(seed))
            for _ in 0..<90 {
                let x = Double.random(in: 0...size.width, using: &rng)
                let y = Double.random(in: 0...size.height, using: &rng)
                let r = Double.random(in: 0.4...1.6, using: &rng)
                let alpha = Double.random(in: 0.25...0.9, using: &rng)
                context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r * 2, height: r * 2)), with: .color(.white.opacity(alpha)))
            }
        }
        .allowsHitTesting(false)
    }
}

/// 預覽分享圖、送出到其他 App 或存到相簿
struct ShareCardSheet: View {
    let monster: Monster
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var image: UIImage?

    var body: some View {
        VStack(spacing: 16) {
            Text("分享卡片")
                .font(AppFont.title(18))
                .foregroundStyle(Theme.textPrimary)
                .padding(.top, 22)

            Group {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .shadow(color: monster.rarity.color.opacity(0.35), radius: 20)
                        // Inferno：像素化轉場，卡片像「顯影」一樣從馬賽克變清楚
                        .transition(EffectsMode.shared.isReduced ? .opacity : .pixellate(squares: 28, steps: 24))
                } else {
                    ProgressView().tint(Theme.gold)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(maxHeight: .infinity)

            if let image {
                let shared = Image(uiImage: image)
                ShareLink(
                    item: shared,
                    subject: Text(monster.name),
                    message: Text("我在萬物圖鑑捕捉到了「\(monster.name)」！"),
                    preview: SharePreview(monster.name, image: shared)
                ) {
                    Label("分享或儲存圖片", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(GoldButtonStyle())
            }
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 12)
        .task {
            // 先讓畫面出來再畫（第一次大概 0.1～0.2 秒）
            try? await Task.sleep(for: .milliseconds(50))
            let rendered = ShareCardView.render(monster: monster, trainerName: app.trainer.name, friendCode: app.trainer.friendCode)
            withAnimation(.easeOut(duration: 0.9)) { image = rendered }
        }
    }
}
