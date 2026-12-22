// 把 GeminiAssets/（或 --from 指定的資料夾）的圖片匯入 Assets.xcassets
// 用法（在專案根目錄）：
//   swiftc -O tools/import_assets.swift -o /tmp/import_assets && /tmp/import_assets
//   /tmp/import_assets --from GPUAssets bg_brawl npc_fish npc_zhe npc_qing brawl_trophy
//
// - demo_*、brawl_trophy、doctor_portrait：用 Vision 去背，裁切到主體並留白，輸出透明 PNG
// - doctor_avatar、npc_*：偵測臉部，裁成正方形大頭照並去背
// - bg_*、onboarding_*、card_back：轉成 JPEG
// - app_icon：輸出 1024 PNG 到 AppIcon，並另存 app_icon_art 給 App 內使用
// 沒有列名稱就匯入 GeminiAssets 的整套素材。
import AppKit
import CoreImage
import Vision

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
var arguments = Array(CommandLine.arguments.dropFirst())
var sourceFolder = "GeminiAssets"
if let flag = arguments.firstIndex(of: "--from"), flag + 1 < arguments.count {
    sourceFolder = arguments[flag + 1]
    arguments.removeSubrange(flag...(flag + 1))
}
let source = root.appendingPathComponent(sourceFolder)
let catalog = root.appendingPathComponent("Omnidex/Resources/Assets.xcassets")
let ciContext = CIContext()

func fail(_ message: String) -> Never {
    FileHandle.standardError.write((message + "\n").data(using: .utf8)!)
    exit(1)
}

func loadCGImage(_ name: String) -> CGImage? {
    let candidates = ["webp", "png", "jpg", "jpeg"].map { source.appendingPathComponent("\(name).\($0)") }
    guard let url = candidates.first(where: { FileManager.default.fileExists(atPath: $0.path) }),
          let src = CGImageSourceCreateWithURL(url as CFURL, nil),
          let image = CGImageSourceCreateImageAtIndex(src, 0, nil) else { return nil }
    return image
}

/// Vision 前景遮罩，回傳去背後的圖（原尺寸）以及主體範圍
func cutout(_ image: CGImage) throws -> (CGImage, CGRect) {
    let handler = VNImageRequestHandler(cgImage: image)
    let request = VNGenerateForegroundInstanceMaskRequest()
    try handler.perform([request])
    guard let observation = request.results?.first else { fail("找不到主體") }
    let buffer = try observation.generateMaskedImage(ofInstances: observation.allInstances, from: handler, croppedToInstancesExtent: false)
    let ci = CIImage(cvPixelBuffer: buffer)
    guard let cg = ciContext.createCGImage(ci, from: ci.extent) else { fail("無法輸出遮罩") }
    return (cg, alphaBounds(cg))
}

/// 找出 alpha > 門檻的範圍（左上為原點）
func alphaBounds(_ image: CGImage, threshold: UInt8 = 24) -> CGRect {
    let w = image.width, h = image.height
    var pixels = [UInt8](repeating: 0, count: w * h * 4)
    let ctx = CGContext(data: &pixels, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
    var minX = w, minY = h, maxX = 0, maxY = 0
    for y in 0..<h {
        for x in 0..<w where pixels[(y * w + x) * 4 + 3] > threshold {
            minX = min(minX, x); maxX = max(maxX, x)
            minY = min(minY, y); maxY = max(maxY, y)
        }
    }
    guard maxX >= minX else { return CGRect(x: 0, y: 0, width: w, height: h) }
    return CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
}

/// 把 rect（左上原點）範圍畫進 canvas 大小的透明畫布
func render(_ image: CGImage, crop: CGRect, canvas: CGSize, place: CGRect) -> CGImage {
    let ctx = CGContext(data: nil, width: Int(canvas.width), height: Int(canvas.height), bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.interpolationQuality = .high
    ctx.clear(CGRect(origin: .zero, size: canvas))
    // CGContext 的原點在左下，把左上座標換過來
    let cropped = image.cropping(to: crop)!
    let flippedPlace = CGRect(x: place.minX, y: canvas.height - place.maxY, width: place.width, height: place.height)
    ctx.draw(cropped, in: flippedPlace)
    return ctx.makeImage()!
}

func writePNG(_ image: CGImage, to url: URL) {
    let rep = NSBitmapImageRep(cgImage: image)
    guard let data = rep.representation(using: .png, properties: [:]) else { fail("PNG 失敗") }
    try! data.write(to: url)
}

func writeJPEG(_ image: CGImage, to url: URL, maxSide: Int? = nil) {
    var img = image
    if let maxSide, max(image.width, image.height) > maxSide {
        let k = Double(maxSide) / Double(max(image.width, image.height))
        let size = CGSize(width: (Double(image.width) * k).rounded(), height: (Double(image.height) * k).rounded())
        img = render(image, crop: CGRect(x: 0, y: 0, width: image.width, height: image.height), canvas: size, place: CGRect(origin: .zero, size: size))
    }
    let rep = NSBitmapImageRep(cgImage: img)
    guard let data = rep.representation(using: .jpeg, properties: [.compressionFactor: 0.86]) else { fail("JPEG 失敗") }
    try! data.write(to: url)
}

func makeImageSet(_ name: String, file: String) -> URL {
    let dir = catalog.appendingPathComponent("\(name).imageset")
    try? FileManager.default.removeItem(at: dir)
    try! FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let json = """
    {
      "images" : [ { "filename" : "\(file)", "idiom" : "universal" } ],
      "info" : { "author" : "xcode", "version" : 1 }
    }
    """
    try! json.write(to: dir.appendingPathComponent("Contents.json"), atomically: true, encoding: .utf8)
    return dir.appendingPathComponent(file)
}

// MARK: - 物靈：去背、置中、正方形

func importCreature(_ name: String, side: CGFloat = 768, padding: CGFloat = 0.06) throws {
    guard let image = loadCGImage(name) else { print("略過 \(name)（找不到檔案）"); return }
    let (masked, bounds) = try cutout(image)
    let inner = side * (1 - padding * 2)
    let k = inner / max(bounds.width, bounds.height)
    let w = bounds.width * k, h = bounds.height * k
    let place = CGRect(x: (side - w) / 2, y: (side - h) / 2, width: w, height: h)
    let out = render(masked, crop: bounds, canvas: CGSize(width: side, height: side), place: place)
    writePNG(out, to: makeImageSet(name, file: "\(name).png"))
    print("✓ \(name)  主體 \(Int(bounds.width))×\(Int(bounds.height))")
}

// MARK: - 博士半身像：去背，保留原比例，底部貼齊

func importPortrait(_ name: String, maxHeight: CGFloat = 900) throws {
    guard let image = loadCGImage(name) else { print("略過 \(name)"); return }
    let (masked, bounds) = try cutout(image)
    let k = min(1, maxHeight / bounds.height)
    let size = CGSize(width: (bounds.width * k).rounded(), height: (bounds.height * k).rounded())
    let out = render(masked, crop: bounds, canvas: size, place: CGRect(origin: .zero, size: size))
    writePNG(out, to: makeImageSet(name, file: "\(name).png"))
    print("✓ \(name)  \(Int(size.width))×\(Int(size.height))")
}

// MARK: - 博士頭像：找臉、裁正方形、去背

func importAvatar(_ name: String, side: CGFloat = 512) throws {
    guard let image = loadCGImage(name) else { print("略過 \(name)"); return }
    let W = CGFloat(image.width), H = CGFloat(image.height)
    let faceRequest = VNDetectFaceRectanglesRequest()
    try VNImageRequestHandler(cgImage: image).perform([faceRequest])
    // Vision 的座標：0~1、左下原點
    let face = faceRequest.results?.max(by: { $0.boundingBox.width < $1.boundingBox.width })?.boundingBox
    var crop: CGRect
    if let face {
        let fx = face.midX * W, fy = (1 - face.midY) * H
        let s = min(max(face.width * W, face.height * H) * 2.3, min(W, H))
        crop = CGRect(x: fx - s / 2, y: fy - s / 2 + s * 0.08, width: s, height: s)
    } else {
        let s = min(W, H) * 0.62
        crop = CGRect(x: (W - s) / 2, y: H * 0.05, width: s, height: s)
    }
    crop.origin.x = min(max(0, crop.origin.x), W - crop.width)
    crop.origin.y = min(max(0, crop.origin.y), H - crop.height)
    crop = crop.integral
    let (masked, _) = try cutout(image)
    let out = render(masked, crop: crop, canvas: CGSize(width: side, height: side), place: CGRect(x: 0, y: 0, width: side, height: side))
    writePNG(out, to: makeImageSet(name, file: "\(name).png"))
    print("✓ \(name)  臉部\(face == nil ? "未偵測到，改用中上方" : "已偵測")")
}

// MARK: - 訓練家頭像（小動物）：整顆頭連耳朵都要在，不找人臉，依主體寬度裁上半部

func importMascot(_ name: String, side: CGFloat = 384) throws {
    guard let image = loadCGImage(name) else { print("略過 \(name)"); return }
    let (masked, bounds) = try cutout(image)
    // 頭像是圓形的，四周留空間，耳朵和帽子才不會被切掉；下半身超出去的部分不要
    let width = side * 0.8, k = width / bounds.width
    let crop = CGRect(x: bounds.minX, y: bounds.minY, width: bounds.width, height: min(bounds.height, side * 0.91 / k))
    let place = CGRect(x: (side - width) / 2, y: side * 0.09, width: width, height: crop.height * k)
    let out = render(masked, crop: crop, canvas: CGSize(width: side, height: side), place: place)
    writePNG(out, to: makeImageSet(name, file: "\(name).png"))
    print("✓ \(name)")
}

// MARK: - 場景圖

func importScene(_ name: String, maxSide: Int = 1600) {
    guard let image = loadCGImage(name) else { print("略過 \(name)"); return }
    writeJPEG(image, to: makeImageSet(name, file: "\(name).jpg"), maxSide: maxSide)
    print("✓ \(name)  \(image.width)×\(image.height)")
}

// MARK: - App 圖示

func importIcon() {
    guard let image = loadCGImage("app_icon") else { print("略過 app_icon"); return }
    let size = CGSize(width: 1024, height: 1024)
    // 去掉 alpha，App Store 圖示不能有透明
    let ctx = CGContext(data: nil, width: 1024, height: 1024, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    ctx.interpolationQuality = .high
    ctx.draw(image, in: CGRect(origin: .zero, size: size))
    let icon = ctx.makeImage()!
    writePNG(icon, to: catalog.appendingPathComponent("AppIcon.appiconset/AppIcon.png"))
    writeJPEG(icon, to: makeImageSet("app_icon_art", file: "app_icon_art.jpg"), maxSide: 512)
    print("✓ AppIcon、app_icon_art")
}

/// 依名稱判斷要怎麼處理
func importAsset(_ name: String) throws {
    switch name {
    case "app_icon": importIcon()
    case "doctor_portrait": try importPortrait(name)
    case "doctor_avatar": try importAvatar(name)
    case _ where name.hasPrefix("npc_"): try importAvatar(name)
    case _ where name.hasPrefix("trainer_"): try importMascot(name)
    case _ where name.hasPrefix("spirit_"): try importCreature(name, side: 640)
    case _ where name.hasPrefix("demo_") || name == "brawl_trophy": try importCreature(name)
    default: importScene(name)
    }
}

if !arguments.isEmpty {
    do {
        for name in arguments { try importAsset(name) }
    } catch {
        fail("匯入失敗：\(error)")
    }
    exit(0)
}

do {
    for name in ["demo_slipper", "demo_headphones", "demo_mug", "demo_scissors",
                 "demo_luroufan", "demo_sprout", "demo_umbrella", "demo_notebook"] {
        try importCreature(name)
    }
    try importPortrait("doctor_portrait")
    try importAvatar("doctor_avatar")
    for name in ["bg_capture", "bg_battle", "card_back", "onboarding_1", "onboarding_2", "onboarding_3"] {
        importScene(name)
    }
    importIcon()
} catch {
    fail("匯入失敗：\(error)")
}
