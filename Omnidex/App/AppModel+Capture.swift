import SwiftUI

// MARK: - 背景鑑定

extension AppModel {
    /// 鑑定畫面按「背景鑑定」：畫面關掉，鑑定繼續跑；完成後自動收進圖鑑並提示
    func continueInBackground(_ pipeline: CapturePipeline) {
        pipeline.isInBackground = true
        pipeline.onSettled = { [weak self] settled in self?.finishBackgroundCapture(settled) }
        backgroundCaptures.append(pipeline)
        // 交接的那一刻剛好跑完了
        if !pipeline.isWorking { finishBackgroundCapture(pipeline) }
    }

    private func finishBackgroundCapture(_ pipeline: CapturePipeline) {
        guard let index = backgroundCaptures.firstIndex(where: { $0 === pipeline }) else { return }
        backgroundCaptures.remove(at: index)
        pipeline.onSettled = nil

        if pipeline.stage == .finished, let monster = pipeline.draft, let context = pipeline.captureContext {
            didCapture(monster, context: context)
            Haptics.success()
            showToast(
                icon: "sparkles",
                title: String(localized: "「\(monster.name)」鑑定完成！"),
                message: String(localized: "\(monster.rarity.name) · 已收進圖鑑")
            )
        } else if case .failed(let message) = pipeline.stage {
            Haptics.error()
            showToast(icon: "exclamationmark.triangle.fill", title: String(localized: "背景鑑定沒有成功"), message: message, tint: Theme.danger)
        }

        // 沒有開著的捕捉畫面，就把預先載入的模型放掉（晚到的插圖仍會畫完存檔）
        if backgroundCaptures.isEmpty, !isCapturePresented {
            pipeline.teardown()
        }
    }

    /// 登出時：還在背景跑的鑑定不能收進下一個登入的帳號，直接停掉
    func cancelBackgroundCaptures() {
        guard !backgroundCaptures.isEmpty else { return }
        for pipeline in backgroundCaptures {
            pipeline.onSettled = nil
            pipeline.onLateArt = nil
            pipeline.reset()
            pipeline.teardown()
        }
        backgroundCaptures = []
    }
}
