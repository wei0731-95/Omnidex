import Vision
import CoreImage
import UIKit

struct VisionLabel: Sendable, Equatable {
    var identifier: String
    var confidence: Float
}

struct VisionResult: Sendable {
    var labels: [VisionLabel]
    /// 這台裝置能不能跑物品辨識（模擬器沒有模型時為 false）
    var classifierAvailable = true
}

/// 用 Vision 辨識物品標籤並去背。全部在本機執行。
///
/// 辨識很快（零點幾秒），去背比較慢，兩個分開跑：辨識完就能往下鑑定，去背好了再補到畫面上。
/// 傳進來的圖已經縮小並轉正（見 `ImageStore.downsample`），所以方向一律是 `.up`。
enum VisionService {

    static func classify(_ image: CGImage) async -> VisionResult {
        await Task.detached(priority: .userInitiated) {
            let handler = VNImageRequestHandler(cgImage: image, orientation: .up)
            let request = VNClassifyImageRequest()
            do {
                try handler.perform([request])
                let labels = (request.results ?? [])
                    .filter { $0.confidence > 0.1 }
                    .prefix(10)
                    .map { VisionLabel(identifier: $0.identifier, confidence: $0.confidence) }
                return VisionResult(labels: Array(labels), classifierAvailable: true)
            } catch {
                return VisionResult(labels: [], classifierAvailable: false)
            }
        }.value
    }

    /// 去背後的物品（透明背景）；失敗時為 nil，不影響捕捉
    static func cutout(_ image: CGImage) async -> CGImage? {
        await Task.detached(priority: .userInitiated) {
            let handler = VNImageRequestHandler(cgImage: image, orientation: .up)
            let request = VNGenerateForegroundInstanceMaskRequest()
            guard (try? handler.perform([request])) != nil,
                  let observation = request.results?.first,
                  let buffer = try? observation.generateMaskedImage(
                      ofInstances: observation.allInstances,
                      from: handler,
                      croppedToInstancesExtent: true
                  ) else { return nil }
            let ciImage = CIImage(cvPixelBuffer: buffer)
            return ImageStore.ciContext.createCGImage(ciImage, from: ciImage.extent)
        }.value
    }
}

extension CGImagePropertyOrientation {
    init(_ orientation: UIImage.Orientation) {
        switch orientation {
        case .up: self = .up
        case .upMirrored: self = .upMirrored
        case .down: self = .down
        case .downMirrored: self = .downMirrored
        case .left: self = .left
        case .leftMirrored: self = .leftMirrored
        case .right: self = .right
        case .rightMirrored: self = .rightMirrored
        @unknown default: self = .up
        }
    }
}
