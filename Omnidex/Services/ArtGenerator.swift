import Foundation
import ImagePlayground
import CoreGraphics

/// 用 Image Playground 在本機生成物靈插圖。失敗時回傳 nil，卡片改用去背照片。
///
/// 建立 `ImageCreator` 要載入模型，很花時間；開相機時就先建好（`prewarm`），之後每次捕捉共用同一個。
@MainActor
enum ArtGenerator {

    private static var creatorTask: Task<ImageCreator?, Never>?

    /// 開相機時呼叫：先把繪圖模型載入
    static func prewarm() {
        _ = creator()
    }

    /// 關掉相機時呼叫：不再佔著繪圖模型（正在畫的插圖會自己畫完）
    static func release() {
        creatorTask = nil
    }

    private static func creator() -> Task<ImageCreator?, Never> {
        if let creatorTask { return creatorTask }
        let task = Task<ImageCreator?, Never> {
            // 裝置不支援或 Apple Intelligence 未開啟（模擬器也會走這裡）時為 nil
            try? await ImageCreator()
        }
        creatorTask = task
        return task
    }

    static func generate(label: String, element: Element, evolved stage: Int = 0) async -> CGImage? {
        guard let creator = await creator().value else {
            creatorTask = nil   // 下次再試（例如模型剛下載好）
            return nil
        }

        let styles = creator.availableStyles
        let style: ImagePlaygroundStyle
        if styles.contains(.animation) {
            style = .animation
        } else if let first = styles.first {
            style = first
        } else {
            return nil
        }

        let object = label.replacingOccurrences(of: "_", with: " ")
        var prompt = "a cute original fantasy creature born from a \(object), "
            + "\(element.artPrompt) color theme, full body, big shiny eyes, friendly face, simple plain background"
        if stage > 0 {
            prompt += ", evolved majestic form with glowing aura and ornate details"
        }

        do {
            let images = creator.images(for: [.text(prompt)], style: style, limit: 1)
            for try await image in images {
                return image.cgImage
            }
        } catch {
            return nil
        }
        return nil
    }

    /// 生成並在背景執行緒編碼成可以存進資料庫的 Data
    static func generateData(label: String, element: Element, evolved stage: Int = 0) async -> Data? {
        guard let image = await generate(label: label, element: element, evolved: stage) else { return nil }
        // 繪圖模型一定會畫背景，直接放上卡片就是一塊方形；去背後物靈才像站在卡片裡
        let cutout = await VisionService.cutout(image)
        return await Task.detached(priority: .userInitiated) {
            if let cutout {
                return ImageStore.encode(ImageStore.scaled(ImageStore.squared(cutout), maxPixel: 900), allowAlpha: true)
            }
            // 去背失敗就留滿版的圖，存 JPEG：比 PNG 小好幾倍（顯示時會把邊緣柔化）
            return ImageStore.encode(ImageStore.scaled(image, maxPixel: 1024), allowAlpha: false, quality: 0.9)
        }.value
    }
}
