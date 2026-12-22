import SwiftUI

/// 物靈詳細頁：在照片、插圖、顯卡插圖之間切換，或請自己的電腦重畫一張
struct ArtPickerPanel: View {
    let monster: Monster
    @Environment(AppModel.self) private var app
    @AppStorage(GPUPainter.enabledKey) private var gpuEnabled = false

    var body: some View {
        let _ = ImageRevisionSignal.shared.tick   // 新的圖畫好時重畫
        let painting = app.isPaintingWithGPU(monster)
        let canPaint = gpuEnabled && app.canPaintWithGPU(monster)
        let sources = ArtSource.allCases.filter { monster.hasArt($0) || ($0 == .gpu && canPaint) }
        // 只有一種圖、也不能重畫，就沒有東西可以選
        if sources.count > 1 {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label("插圖", systemImage: "photo.artframe")
                        .font(AppFont.title(17))
                        .foregroundStyle(Theme.textPrimary)
                    Spacer()
                    if canPaint && monster.hasArt(.gpu) {
                        Button {
                            Haptics.tap()
                            app.paintWithGPU(monster)
                        } label: {
                            Label("重畫", systemImage: "arrow.clockwise")
                        }
                        .buttonStyle(PillButtonStyle())
                        .disabled(painting)
                        .opacity(painting ? 0.4 : 1)
                    }
                }
                HStack(alignment: .top, spacing: 12) {
                    ForEach(sources) { source in
                        option(source, painting: source == .gpu && painting)
                    }
                    ForEach(sources.count..<3, id: \.self) { _ in Color.clear.frame(maxWidth: .infinity, maxHeight: 1) }
                }
                if painting {
                    Text("你的電腦正在畫，可以先去做別的事，畫好會通知你。")
                        .font(AppFont.ui(12))
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            .padding(16)
            .glassCard()
            .animation(.smooth, value: painting)
        }
    }

    private func option(_ source: ArtSource, painting: Bool) -> some View {
        let selected = monster.artSource == source
        let exists = monster.hasArt(source)
        return Button {
            Haptics.selection()
            if exists {
                withAnimation(.smooth) { app.setArtSource(source, for: monster) }
            } else {
                app.paintWithGPU(monster)
            }
        } label: {
            VStack(spacing: 7) {
                ZStack {
                    ElementStage(element: monster.element, intensity: 0.7)
                    if let image = thumbnail(source) {
                        Image(uiImage: image)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .padding(source == .photo && monster.cutoutImage == nil ? 0 : 8)
                    } else if !painting {
                        Image(systemName: "wand.and.stars")
                            .font(.system(size: 26, weight: .bold))
                            .foregroundStyle(Theme.goldGradient)
                    }
                    if painting {
                        Color.black.opacity(0.45)
                        ProgressView().tint(Theme.gold)
                    }
                }
                .aspectRatio(1, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                // 背景的大圖示會超出框外，裁掉的部分還是點得到，會擋住旁邊的按鈕
                .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(selected ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(Theme.border), lineWidth: selected ? 2.5 : 1)
                }
                Text(title(source, exists: exists, painting: painting))
                    .font(AppFont.title(13))
                    .foregroundStyle(selected ? Theme.goldLight : Theme.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
        .buttonStyle(PressableStyle())
        .disabled(painting && !exists)
        .frame(maxWidth: .infinity)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func title(_ source: ArtSource, exists: Bool, painting: Bool) -> String {
        switch source {
        case .photo: String(localized: "照片")
        case .illustration: String(localized: "插圖")
        case .gpu: exists ? String(localized: "顯卡插圖") : painting ? String(localized: "繪製中") : String(localized: "用顯卡畫")
        }
    }

    private func thumbnail(_ source: ArtSource) -> UIImage? {
        let id = monster.monsterID
        return switch source {
        case .photo: ImageStore.image(data: monster.cutoutImage ?? monster.photo, id: id, kind: "pick-photo", size: .tile)
        case .illustration: ImageStore.image(data: monster.artImage, id: id, kind: "pick-art", size: .tile)
            ?? monster.artAssetName.flatMap { ImageStore.asset($0, size: .tile) }
        case .gpu: ImageStore.image(data: monster.gpuArtImage, id: id, kind: "pick-gpu", size: .tile)
        }
    }
}
