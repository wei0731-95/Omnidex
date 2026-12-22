import SwiftUI

// MARK: - 用自己的顯卡畫插圖

extension AppModel {
    /// 有原本的照片才能重畫（示範物靈、別人送的沒有）
    func canPaintWithGPU(_ monster: Monster) -> Bool {
        monster.cutoutImage != nil || monster.photo != nil
    }

    func isPaintingWithGPU(_ monster: Monster) -> Bool {
        gpuPainting.contains(monster.monsterID)
    }

    /// 在背景請電腦重畫，畫好自動換上。畫面可以先關掉。
    func paintWithGPU(_ monster: Monster) {
        let id = monster.monsterID
        guard !gpuPainting.contains(id) else { return }
        guard let base = GPUPainter.configuredURL else {
            showToast(icon: "desktopcomputer.trianglebadge.exclamationmark", title: String(localized: "還沒設定顯卡電腦"),
                      message: String(localized: "到「我的 → 顯卡插圖」填上電腦的位址。"), tint: Theme.danger)
            return
        }
        guard let image = monster.cutoutImage ?? monster.photo else { return }
        let stage = monster.evolutionStage
        let request = GPUPainter.Request(
            image: image, object: LabelNames.promptName(monster.sourceLabel), element: monster.element, stage: stage, strength: GPUPainter.strength
        )
        gpuPainting.insert(id)
        Task {
            do throws(GPUPainter.Failure) {
                let art = try await GPUPainter.paint(request, on: base)
                gpuPainting.remove(id)
                // 畫的期間進化了、或已經送人，就不要換上舊的樣子
                guard let monster = self.monster(id: id), monster.evolutionStage == stage else { return }
                monster.gpuArtImage = art
                monster.artSource = .gpu
                artChanged(monster)
                Haptics.success()
                SoundFX.shared.play(.reveal, volume: 0.7)
                showToast(icon: "paintbrush.pointed.fill", title: String(localized: "「\(monster.name)」的新插圖畫好了！"))
            } catch {
                gpuPainting.remove(id)
                guard self.monster(id: id) != nil else { return }
                Haptics.error()
                showToast(icon: "exclamationmark.triangle.fill", title: String(localized: "顯卡插圖沒有完成"), message: error.message, tint: Theme.danger)
            }
        }
    }

    /// 切換要顯示哪一張
    func setArtSource(_ source: ArtSource, for monster: Monster) {
        guard monster.artSource != source, monster.hasArt(source) else { return }
        monster.artSource = source
        artChanged(monster)
    }

    /// 圖換了：讓快取失效、存檔、同步到雲端、小工具和防守隊伍
    func artChanged(_ monster: Monster) {
        guard let context, monster.modelContext != nil else { return }
        ImageStore.invalidate(monster.monsterID)
        try? context.save()
        pushToCloud(monster)
        if trainer.partnerID == monster.monsterID { updateWidget() }
        if trainer.defenseIDs.contains(monster.monsterID) { scheduleSync() }
    }
}
