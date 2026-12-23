import UIKit
import ImageIO
import CoreImage
import UniformTypeIdentifiers

/// 圖片快取與轉檔。
///
/// SwiftData 裡的圖是壓縮過的 Data。以前每次畫面重繪都 `UIImage(data:)`，同一張圖在主執行緒被反覆解碼，
/// 圖鑑捲動、對戰動畫都會掉格。這裡把「解碼並縮到需要的大小」的結果留著，同一張圖只解一次。
enum ImageStore {

    /// 要多大的圖。格子裡的小圖不需要解出整張大圖。
    enum Size: Int, Sendable {
        case tile = 520   // 圖鑑格子、隊伍小格、清單（最大約 170pt 寬）
        case full = 960   // 大卡、對戰、詳細頁
    }

    final class Entry {
        let image: UIImage?
        let isCutout: Bool
        init(image: UIImage?, isCutout: Bool) {
            self.image = image
            self.isCutout = isCutout
        }
        var cost: Int {
            guard let cg = image?.cgImage else { return 1 }
            return cg.bytesPerRow * cg.height
        }
    }

    final class TextEntry {
        let value: String?
        init(_ value: String?) { self.value = value }
    }

    // NSCache 本身是執行緒安全的
    nonisolated(unsafe) private static let images: NSCache<NSString, Entry> = {
        let cache = NSCache<NSString, Entry>()
        cache.totalCostLimit = 140 * 1024 * 1024
        return cache
    }()
    nonisolated(unsafe) private static let texts: NSCache<NSString, TextEntry> = {
        let cache = NSCache<NSString, TextEntry>()
        cache.countLimit = 200
        return cache
    }()

    nonisolated(unsafe) private static let datas: NSCache<NSString, NSData> = {
        let cache = NSCache<NSString, NSData>()
        cache.countLimit = 20
        return cache
    }()

    private static let lock = NSLock()
    nonisolated(unsafe) private static var revisions: [String: Int] = [:]

    /// 共用的 Core Image context（建立很貴，而且可以跨執行緒共用）
    static let ciContext = CIContext(options: [.cacheIntermediates: false])

    private static func revision(_ id: String) -> Int {
        lock.lock(); defer { lock.unlock() }
        return revisions[id] ?? 0
    }

    /// 某隻物靈的圖換了（進化、插圖晚到），讓舊的快取失效，畫面會自動重畫
    static func invalidate(_ id: String) {
        lock.lock()
        revisions[id, default: 0] += 1
        lock.unlock()
        Task { @MainActor in ImageRevisionSignal.shared.tick += 1 }
    }

    private static func key(_ id: String, _ kind: String, _ extra: Int = 0) -> NSString {
        "\(id)#\(revision(id))#\(kind)#\(extra)" as NSString
    }

    // MARK: 物靈的顯示圖

    /// 解出一隻物靈顯示圖需要的資料（可以帶到背景執行緒）
    struct DisplaySource: Sendable {
        var id: String
        var stage: Int
        var art: Data?
        var assetName: String?
        var cutout: Data?

        init(_ monster: Monster) {
            id = monster.monsterID
            stage = monster.evolutionStage
            // 選了照片就只用照片；其他情況選到的圖壞了還有照片可以墊
            let source = monster.artSource
            art = source == .photo ? nil : monster.activeImageData
            assetName = monster.activeAssetName
            cutout = monster.cutoutImage ?? (source == .photo ? monster.photo : nil)
        }
    }

    /// 插圖 > 內建素材 > 去背照片。結果會快取，主執行緒呼叫。
    static func display(for monster: Monster, size: Size = .full) -> Entry {
        let cacheKey = key(monster.monsterID, "display-\(monster.evolutionStage)", size.rawValue)
        if let hit = images.object(forKey: cacheKey) { return hit }
        return makeEntry(DisplaySource(monster), size: size)
    }

    private static func makeEntry(_ source: DisplaySource, size: Size) -> Entry {
        let cacheKey = key(source.id, "display-\(source.stage)", size.rawValue)
        if let hit = images.object(forKey: cacheKey) { return hit }
        let entry: Entry
        if let data = source.art, let image = decode(data, maxPixel: size.rawValue) {
            entry = Entry(image: image, isCutout: false)
        } else if let name = source.assetName, let image = asset(name, size: size) {
            entry = Entry(image: image, isCutout: false)
        } else if let data = source.cutout, let image = decode(data, maxPixel: size.rawValue) {
            entry = Entry(image: image, isCutout: true)
        } else {
            entry = Entry(image: nil, isCutout: false)
        }
        images.setObject(entry, forKey: cacheKey, cost: entry.cost)
        return entry
    }

    /// 在背景先把一批圖解好（開 App 時圖鑑第一頁用），畫面要用時直接從快取拿
    static func prewarm(_ sources: [DisplaySource], size: Size) async {
        await withTaskGroup(of: Void.self) { group in
            for source in sources {
                group.addTask(priority: .userInitiated) { _ = makeEntry(source, size: size) }
            }
        }
    }

    /// 任意 Data 圖（原照片、戰鬥單位、好友快照的縮圖）
    static func image(data: Data?, id: String, kind: String, size: Size = .full) -> UIImage? {
        guard let data else { return nil }
        let cacheKey = key(id, kind, size.rawValue &+ data.count)
        if let hit = images.object(forKey: cacheKey) { return hit.image }
        let entry = Entry(image: decode(data, maxPixel: size.rawValue), isCutout: false)
        images.setObject(entry, forKey: cacheKey, cost: entry.cost)
        return entry.image
    }

    static func asset(_ name: String, size: Size) -> UIImage? {
        let cacheKey = "asset#\(name)#\(size.rawValue)" as NSString
        if let hit = images.object(forKey: cacheKey) { return hit.image }
        guard let original = UIImage(named: name) else { return nil }
        let longest = max(original.size.width, original.size.height) * original.scale
        let image: UIImage
        if longest > CGFloat(size.rawValue) {
            let ratio = CGFloat(size.rawValue) / longest
            let target = CGSize(width: original.size.width * original.scale * ratio, height: original.size.height * original.scale * ratio)
            image = original.preparingThumbnail(of: target) ?? original
        } else {
            image = original.preparingForDisplay() ?? original
        }
        let entry = Entry(image: image, isCutout: false)
        images.setObject(entry, forKey: cacheKey, cost: entry.cost)
        return image
    }

    // MARK: 上傳用的縮圖（base64）

    /// 上傳雲端用的縮圖。以前每次同步都在主執行緒重新縮圖編碼，現在算一次就留著。
    static func thumbnailBase64(for monster: Monster, maxSide: Int) -> String? {
        let cacheKey = key(monster.monsterID, "b64-\(monster.evolutionStage)", maxSide)
        if let hit = texts.object(forKey: cacheKey) { return hit.value }
        var value: String?
        if let data = monster.activeImageData, let cg = downsample(data, maxPixel: maxSide) {
            value = encode(cg, quality: 0.72)?.base64EncodedString()
        } else if let name = monster.activeAssetName, let cg = asset(name, size: .tile)?.cgImage {
            value = encode(cg, quality: 0.72)?.base64EncodedString()
        }
        texts.setObject(TextEntry(value), forKey: cacheKey)
        return value
    }

    /// 小工具用的夥伴圖（PNG），同樣快取
    static func widgetImageData(for monster: Monster) -> Data? {
        let cacheKey = key(monster.monsterID, "widget-\(monster.evolutionStage)", 400)
        if let hit = datas.object(forKey: cacheKey) { return hit as Data }
        var data: Data?
        if let source = monster.activeImageData, let cg = downsample(source, maxPixel: 400) {
            data = UIImage(cgImage: cg).pngData()
        } else if let name = monster.activeAssetName, let image = asset(name, size: .tile) {
            data = image.pngData()
        }
        if let data { datas.setObject(data as NSData, forKey: cacheKey) }
        return data
    }

    // MARK: 解碼與編碼（任何執行緒都可以用）

    /// 用 ImageIO 直接解出縮小後的圖：比「先解整張再縮」快很多，也順便轉正方向。
    static func downsample(_ data: Data, maxPixel: Int) -> CGImage? {
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions) else { return nil }
        let options = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
        ] as CFDictionary
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options)
    }

    /// 解碼成可以直接上螢幕的圖（解碼在這裡就做完，畫的時候不會再解一次）
    static func decode(_ data: Data, maxPixel: Int) -> UIImage? {
        downsample(data, maxPixel: maxPixel).map { UIImage(cgImage: $0) }
    }

    static func hasAlpha(_ image: CGImage) -> Bool {
        switch image.alphaInfo {
        case .none, .noneSkipFirst, .noneSkipLast: false
        default: true
        }
    }

    /// 有透明的存 PNG，其他存 JPEG（小很多，編碼也快）
    static func encode(_ image: CGImage, allowAlpha: Bool = true, quality: CGFloat = 0.88) -> Data? {
        let png = allowAlpha && hasAlpha(image)
        let data = NSMutableData()
        let type = (png ? UTType.png : UTType.jpeg).identifier as CFString
        guard let destination = CGImageDestinationCreateWithData(data, type, 1, nil) else { return nil }
        let properties = png ? nil : [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary
        CGImageDestinationAddImage(destination, image, properties)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return data as Data
    }

    /// 把已經在記憶體裡的圖等比縮小
    static func scaled(_ image: CGImage, maxPixel: Int) -> CGImage {
        let longest = max(image.width, image.height)
        guard longest > maxPixel else { return image }
        let ratio = Double(maxPixel) / Double(longest)
        let width = max(1, Int(Double(image.width) * ratio))
        let height = max(1, Int(Double(image.height) * ratio))
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return image }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage() ?? image
    }

    /// 去背後的圖放進正方形，四周留一點空間
    static func squared(_ image: CGImage) -> CGImage {
        let side = Int(Double(max(image.width, image.height)) * 1.06)
        guard let context = CGContext(
            data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return image }
        context.draw(image, in: CGRect(x: (side - image.width) / 2, y: (side - image.height) / 2, width: image.width, height: image.height))
        return context.makeImage() ?? image
    }

    /// 第一次用 Core Image 模糊要編譯濾鏡，很慢；開相機時先在背景做一次
    static func warmUp() {
        Task.detached(priority: .utility) {
            let tiny = CIImage(color: .gray).cropped(to: CGRect(x: 0, y: 0, width: 8, height: 8))
            _ = ciContext.createCGImage(tiny.clampedToExtent().applyingGaussianBlur(sigma: 2).cropped(to: tiny.extent), from: tiny.extent)
        }
    }

    /// 鑑定畫面的背景：先縮成很小再模糊，之後畫面上就不必即時模糊整張大圖
    static func blurredBackdrop(_ image: CGImage) -> CGImage? {
        let small = scaled(image, maxPixel: 140)
        let input = CIImage(cgImage: small)
        let blurred = input.clampedToExtent().applyingGaussianBlur(sigma: 7).cropped(to: input.extent)
        return ciContext.createCGImage(blurred, from: input.extent)
    }
}

/// 圖換了的時候通知畫面重畫（讀 `tick` 的畫面會被追蹤）
@MainActor
@Observable
final class ImageRevisionSignal {
    static let shared = ImageRevisionSignal()
    var tick = 0
}
