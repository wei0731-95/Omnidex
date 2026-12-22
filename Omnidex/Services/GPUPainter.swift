import UIKit
import CoreGraphics

/// 用自己電腦上的顯示卡，把拍到的物品畫成物靈。
///
/// 電腦上跑 ComfyUI；App 把去背後的照片直接傳過去（不經過任何其他伺服器），
/// 以圖生圖保留物品的形狀和顏色，再把畫好的圖拿回來去背。
/// 只接受區網或 Tailscale 的位址：連線沒有加密，不能把照片送上公開網路。
enum GPUPainter {

    // MARK: 設定

    static let enabledKey = "gpuArt.enabled"
    static let hostKey = "gpuArt.host"
    static let strengthKey = "gpuArt.strength"

    /// 要保留多少原本物品的樣子
    enum Strength: String, CaseIterable, Identifiable, Sendable {
        case faithful, balanced, creative
        var id: String { rawValue }

        /// 以圖生圖的重畫程度（1 = 完全不看原圖）
        var denoise: Double {
            switch self {
            case .faithful: 0.8
            case .balanced: 0.87
            case .creative: 0.94
            }
        }

        var title: String {
            switch self {
            case .faithful: String(localized: "像實物")
            case .balanced: String(localized: "平衡")
            case .creative: String(localized: "更像物靈")
            }
        }
    }

    static var strength: Strength {
        UserDefaults.standard.string(forKey: strengthKey).flatMap(Strength.init(rawValue:)) ?? .balanced
    }

    static var configuredURL: URL? {
        UserDefaults.standard.string(forKey: hostKey).flatMap(baseURL(from:))
    }

    /// 開關打開，而且位址填好了
    static var isEnabled: Bool {
        UserDefaults.standard.bool(forKey: enabledKey) && configuredURL != nil
    }

    // MARK: 位址

    /// 「192.168.1.20」「192.168.1.20:8188」「http://my-pc.local」都可以；沒寫埠號就用 8188
    static func baseURL(from text: String) -> URL? {
        var text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        if !text.contains("://") { text = "http://" + text }
        guard var parts = URLComponents(string: text), parts.scheme == "http" || parts.scheme == "https",
              let host = parts.host, !host.isEmpty, isPrivate(host) else { return nil }
        if parts.port == nil { parts.port = 8188 }
        parts.path = ""
        parts.query = nil
        parts.fragment = nil
        parts.user = nil
        parts.password = nil
        return parts.url
    }

    /// 只有家裡的網路、Tailscale（100.64.0.0/10）和本機
    static func isPrivate(_ host: String) -> Bool {
        let host = host.lowercased()
        let numbers = host.split(separator: ".", omittingEmptySubsequences: false).map { Int($0) }
        if numbers.count == 4, numbers.allSatisfy({ $0.map { (0...255).contains($0) } ?? false }) {
            let (a, b) = (numbers[0]!, numbers[1]!)
            return a == 10 || a == 127 || (a == 172 && (16...31).contains(b)) || (a == 192 && b == 168) || (a == 100 && (64...127).contains(b))
        }
        return host == "localhost" || host.hasSuffix(".local") || host.hasSuffix(".ts.net") || !host.contains(".")
    }

    // MARK: 連線

    enum Failure: Error, Equatable {
        case badAddress, unreachable, noModel, noPhoto, rejected, timedOut

        var message: String {
            switch self {
            case .badAddress: String(localized: "位址不對。請填家裡電腦的 IP，例如 192.168.1.20。")
            case .unreachable: String(localized: "連不到電腦。確認 ComfyUI 開著，而且手機和電腦在同一個網路。")
            case .noModel: String(localized: "連上了，但 ComfyUI 裡沒有可以用的模型。")
            case .noPhoto: String(localized: "這隻物靈沒有原本的照片，不能重畫。")
            case .rejected: String(localized: "電腦畫到一半失敗了，再試一次看看。")
            case .timedOut: String(localized: "畫太久了，電腦可能正在忙，晚點再試。")
            }
        }
    }

    enum Model: Equatable, Sendable {
        /// Z-Image：模型、文字編碼器、VAE 分開放
        case zImage(unet: String, clip: String, vae: String)
        case checkpoint(String)

        var displayName: String {
            switch self {
            case .zImage(let unet, _, _): unet.lowercased().contains("turbo") ? "Z-Image Turbo" : "Z-Image"
            case .checkpoint(let name): (name as NSString).deletingPathExtension
            }
        }
    }

    struct Server: Equatable, Sendable {
        var gpu: String
        var model: Model
    }

    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 12
        config.waitsForConnectivity = false
        return URLSession(configuration: config)
    }()

    static func connect(_ base: URL) async throws(Failure) -> Server {
        guard let stats = await json(base.appending(path: "system_stats")) else { throw .unreachable }
        let device = (stats["devices"] as? [[String: Any]])?.first?["name"] as? String ?? ""
        func choices(_ node: String, _ field: String) async -> [String] {
            guard let info = await json(base.appending(path: "object_info/\(node)")) else { return [] }
            return Self.choices(in: info, node: node, field: field)
        }
        let unets = await choices("UnetLoaderGGUF", "unet_name") + choices("UNETLoader", "unet_name")
        let model = pickModel(
            unets: unets, clips: await choices("CLIPLoader", "clip_name"), vaes: await choices("VAELoader", "vae_name"),
            checkpoints: await choices("CheckpointLoaderSimple", "ckpt_name")
        )
        guard let model else { throw .noModel }
        return Server(gpu: gpuName(device), model: model)
    }

    /// 「cuda:0 NVIDIA GeForce RTX 3070 : cudaMallocAsync」→「NVIDIA GeForce RTX 3070」
    static func gpuName(_ raw: String) -> String {
        var name = raw.components(separatedBy: " : ").first ?? raw
        if let range = name.range(of: #"^\w+:\d+\s+"#, options: .regularExpression) { name.removeSubrange(range) }
        return name.isEmpty ? "GPU" : name
    }

    static func choices(in info: [String: Any], node: String, field: String) -> [String] {
        let input = (info[node] as? [String: Any])?["input"] as? [String: Any]
        let options = (input?["required"] as? [String: Any])?[field] as? [Any]
        return options?.first as? [String] ?? []
    }

    /// 優先用 Z-Image Turbo（快，8GB 顯存就夠），其次 SDXL
    static func pickModel(unets: [String], clips: [String], vaes: [String], checkpoints: [String]) -> Model? {
        let zimages = unets.filter { $0.lowercased().replacingOccurrences(of: "_", with: "-").contains("z-image") }
        if let unet = zimages.first(where: { $0.lowercased().contains("turbo") }) ?? zimages.first,
           let clip = clips.first(where: { $0.lowercased().contains("qwen") }),
           let vae = vaes.first(where: { $0.lowercased().contains("zimage") }) ?? vaes.first(where: { $0.lowercased().hasPrefix("ae.") }) {
            return .zImage(unet: unet, clip: clip, vae: vae)
        }
        let usable = checkpoints.filter { !$0.lowercased().contains("flux") }
        return (usable.first { $0.lowercased().contains("xl") } ?? usable.first).map(Model.checkpoint)
    }

    // MARK: 畫圖

    struct Request: Sendable {
        /// 去背照片（或原照片）
        var image: Data
        /// 英文的物品名稱，例如 "coffee mug"；不知道是什麼就給 nil
        var object: String?
        var element: Element
        var stage: Int
        var strength: Strength
    }

    /// 傳照片過去、等電腦畫好、拿回來去背。回傳可以存進資料庫的 PNG。
    static func paint(_ request: Request, on base: URL) async throws(Failure) -> Data {
        let server = try await connect(base)
        let image = request.image
        let prepared = await Task.detached(priority: .userInitiated) { (canvas(from: image), ColorNames.dominant(in: image)) }.value
        guard let input = prepared.0 else { throw .noPhoto }

        // 1. 照片放在 ComfyUI 的暫存區，電腦重開就會清掉
        guard let name = await upload(input, to: base) else { throw .unreachable }
        let graph = workflow(server.model, imageName: name, request: request, colors: prepared.1, seed: Int.random(in: 1...Int(Int32.max)))
        guard let body = try? JSONSerialization.data(withJSONObject: ["prompt": graph, "client_id": "omnidex"]),
              let id = await post(base.appending(path: "prompt"), body: body, type: "application/json")?["prompt_id"] as? String else { throw .rejected }

        // 2. 等它畫好。中途斷線（切到別的 App、Wi-Fi 晃一下）不算失敗，回來再問一次就好
        let deadline = Date.now.addingTimeInterval(300)
        while true {
            try? await Task.sleep(for: .seconds(1))
            if Task.isCancelled { throw .timedOut }
            if let entry = await json(base.appending(path: "history/\(id)"))?[id] as? [String: Any] {
                if (entry["status"] as? [String: Any])?["status_str"] as? String == "error" { throw .rejected }
                if let file = outputFile(entry) {
                    guard let data = await download(file, from: base) else { throw .unreachable }
                    guard let art = await finish(data) else { throw .rejected }
                    return art
                }
            }
            if Date.now > deadline { throw .timedOut }
        }
    }

    /// 不知道是什麼東西時，多保留一點原圖，不然會畫成不相干的生物
    static func denoise(_ request: Request) -> Double {
        request.strength.denoise - (request.object == nil ? 0.07 : 0)
    }

    static func prompt(object: String?, colors: [String], element: Element, stage: Int) -> String {
        let effect = switch element {
        case .fire: "small warm orange flames and floating embers around it"
        case .water: "small swirling ribbons of water and droplets around it"
        case .thunder: "tiny golden electric sparks around it"
        case .wind: "soft mint-green breeze ribbons and a few leaves around it"
        case .light: "soft golden light motes and tiny stars around it"
        case .dark: "faint violet mist and tiny crescent moons around it"
        }
        let subject = if let object {
            "Turn this \(object) into an adorable chibi fantasy spirit creature: the \(object) itself is the creature's body"
        } else {
            "This everyday household object has come alive as an adorable chibi fantasy spirit creature: the object itself is the creature's body, not an animal, no fur"
        }
        let palette = colors.isEmpty ? "its colours" : "its \(colors.formatted(.list(type: .and).locale(Locale(identifier: "en_US")))) colours"
        var text = subject + " and keeps its exact silhouette, \(palette), its materials and all recognisable parts. "
            + "A cute smiling face with two big eyes appears on its front, with tiny arms and small stubby feet, \(effect). "
            + "All surfaces are plain and unbranded, without any logo, lettering or numbers. "
        if stage > 0 { text += "It is an evolved, more majestic form with ornate golden details, a small crown or cape and a glowing aura. " }
        return text + "Full body, centered with generous empty margin. " + style
    }

    /// 和內建物靈同一種畫風（tools/gpu_art/assets.json 的 creature 用同一段）
    static let style = "Soft painterly cel shading with smooth gradients and fine material detail, thin dark-brown ink outlines, "
        + "big round glossy eyes with detailed irises and white highlights, gentle blush, warm friendly mood, "
        + "refined storybook fantasy card illustration. "
        + "Isolated on a completely plain flat light gray background, no shadow on the ground, no glow behind the character."
    static let negative = "photorealistic, 3d render, flat vector, thick black outline, scary, text, letters, watermark, scenery, floor, multiple characters, human, blurry"

    static func workflow(_ model: Model, imageName: String, request: Request, colors: [String], seed: Int) -> [String: Any] {
        func node(_ type: String, _ inputs: [String: Any]) -> [String: Any] { ["class_type": type, "inputs": inputs] }
        let text = prompt(object: request.object, colors: colors, element: request.element, stage: request.stage)
        var graph: [String: Any] = [
            "photo": node("LoadImage", ["image": "\(imageName) [temp]"]),
            // PreviewImage 存在暫存區，不會在電腦裡留下一堆檔案
            "out": node("PreviewImage", ["images": ["decode", 0]]),
        ]
        let clip: [Any], vae: [Any]
        var sampler: [String: Any] = [
            "seed": seed, "denoise": denoise(request), "model": ["model", 0],
            "positive": ["positive", 0], "negative": ["negative", 0], "latent_image": ["latent", 0],
        ]
        switch model {
        case .zImage(let unet, let clipName, let vaeName):
            clip = ["clip", 0]
            vae = ["vae", 0]
            graph["unet"] = unet.lowercased().hasSuffix(".gguf")
                ? node("UnetLoaderGGUF", ["unet_name": unet])
                : node("UNETLoader", ["unet_name": unet, "weight_dtype": "default"])
            graph["model"] = node("ModelSamplingAuraFlow", ["model": ["unet", 0], "shift": 3.0])
            graph["clip"] = node("CLIPLoader", ["clip_name": clipName, "type": "lumina2"])
            graph["vae"] = node("VAELoader", ["vae_name": vaeName])
            let turbo = unet.lowercased().contains("turbo")
            sampler.merge(["steps": turbo ? 9 : 22, "cfg": turbo ? 1.0 : 4.0, "sampler_name": "res_multistep", "scheduler": "simple"]) { $1 }
        case .checkpoint(let name):
            clip = ["model", 1]
            vae = ["model", 2]
            graph["model"] = node("CheckpointLoaderSimple", ["ckpt_name": name])
            sampler.merge(["steps": 28, "cfg": 6.0, "sampler_name": "dpmpp_2m", "scheduler": "karras"]) { $1 }
        }
        graph["positive"] = node("CLIPTextEncode", ["text": text, "clip": clip])
        graph["negative"] = node("CLIPTextEncode", ["text": negative, "clip": clip])
        graph["latent"] = node("VAEEncode", ["pixels": ["photo", 0], "vae": vae])
        graph["sample"] = node("KSampler", sampler)
        graph["decode"] = node("VAEDecode", ["samples": ["sample", 0], "vae": vae])
        return graph
    }

    // MARK: 圖片前後處理

    /// 物品放在 1024 淺灰方塊中央，四周留空間讓牠長出手腳
    static func canvas(from data: Data, side: Int = 1024) -> Data? {
        guard let image = ImageStore.downsample(data, maxPixel: side) else { return nil }
        let full = CGFloat(side)
        let scale = min(full * 0.74 / CGFloat(image.width), full * 0.74 / CGFloat(image.height))
        let size = CGSize(width: CGFloat(image.width) * scale, height: CGFloat(image.height) * scale)
        guard let context = CGContext(
            data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { return nil }
        context.setFillColor(red: 0.89, green: 0.89, blue: 0.9, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: full, height: full))
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: (full - size.width) / 2, y: (full - size.height) / 2, width: size.width, height: size.height))
        return context.makeImage().flatMap { UIImage(cgImage: $0).pngData() }
    }

    /// 去背、裁到物靈本身、放進正方形
    private static func finish(_ data: Data) async -> Data? {
        guard let image = ImageStore.downsample(data, maxPixel: 1024) else { return nil }
        // 模擬器沒有 Vision 去背模型：背景是純色，用顏色去背
        let cut = if let vision = await VisionService.cutout(image) { vision } else { await Task.detached { PlainBackground.remove(from: image) }.value }
        return await Task.detached(priority: .userInitiated) {
            ImageStore.encode(ImageStore.scaled(squared(cut ?? image), maxPixel: 900), allowAlpha: true)
        }.value
    }

    private static func squared(_ image: CGImage) -> CGImage {
        let side = Int(Double(max(image.width, image.height)) * 1.06)
        guard let context = CGContext(
            data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return image }
        context.draw(image, in: CGRect(x: (side - image.width) / 2, y: (side - image.height) / 2, width: image.width, height: image.height))
        return context.makeImage() ?? image
    }

    // MARK: 傳輸

    private static func json(_ url: URL) async -> [String: Any]? {
        guard let (data, response) = try? await session.data(from: url), (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    }

    private static func post(_ url: URL, body: Data, type: String) async -> [String: Any]? {
        var request = URLRequest(url: url, timeoutInterval: 30)
        request.httpMethod = "POST"
        request.setValue(type, forHTTPHeaderField: "Content-Type")
        guard let (data, response) = try? await session.upload(for: request, from: body), (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    }

    private static func upload(_ png: Data, to base: URL) async -> String? {
        let boundary = "omnidex-\(UUID().uuidString)"
        var body = Data()
        for (name, value) in [("type", "temp"), ("overwrite", "true")] {
            body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n".utf8))
        }
        body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"image\"; filename=\"\(UUID().uuidString).png\"\r\nContent-Type: image/png\r\n\r\n".utf8))
        body.append(png)
        body.append(Data("\r\n--\(boundary)--\r\n".utf8))
        return await post(base.appending(path: "upload/image"), body: body, type: "multipart/form-data; boundary=\(boundary)")?["name"] as? String
    }

    static func outputFile(_ entry: [String: Any]) -> [URLQueryItem]? {
        let images = ((entry["outputs"] as? [String: Any])?["out"] as? [String: Any])?["images"] as? [[String: Any]]
        guard let image = images?.first, let name = image["filename"] as? String else { return nil }
        return [
            URLQueryItem(name: "filename", value: name),
            URLQueryItem(name: "subfolder", value: image["subfolder"] as? String ?? ""),
            URLQueryItem(name: "type", value: image["type"] as? String ?? "temp"),
        ]
    }

    private static func download(_ file: [URLQueryItem], from base: URL) async -> Data? {
        let url = base.appending(path: "view").appending(queryItems: file)
        for _ in 0..<3 {
            if let (data, response) = try? await session.data(from: url), (response as? HTTPURLResponse)?.statusCode == 200 { return data }
            try? await Task.sleep(for: .seconds(1))
        }
        return nil
    }
}

/// 照片裡的主要顏色（英文），寫進描述讓畫出來的物靈保留原本的配色
enum ColorNames {
    static func dominant(in data: Data, limit: Int = 3) -> [String] {
        guard let image = ImageStore.downsample(data, maxPixel: 48) else { return [] }
        let width = image.width, height = image.height
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return [] }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let raw = context.data else { return [] }
        let pixels = raw.bindMemory(to: UInt8.self, capacity: width * height * 4)
        var counts: [String: Int] = [:]
        var total = 0
        for index in 0..<(width * height) where pixels[index * 4 + 3] > 200 {
            counts[name(red: Double(pixels[index * 4]) / 255, green: Double(pixels[index * 4 + 1]) / 255, blue: Double(pixels[index * 4 + 2]) / 255), default: 0] += 1
            total += 1
        }
        return counts.filter { Double($0.value) >= Double(total) * 0.1 }
            .sorted { ($1.value, $0.key) < ($0.value, $1.key) }
            .prefix(limit).map(\.key)
    }

    /// 先看色相再看明暗：深綠色的水壺要叫「深綠」，不能因為暗就變成黑色
    static func name(red: Double, green: Double, blue: Double) -> String {
        let high = max(red, green, blue), low = min(red, green, blue), range = high - low
        let saturation = high > 0 ? range / high : 0
        if high < 0.13 { return "black" }
        if saturation < 0.13 {
            return switch high {
            case ..<0.25: "black"
            case ..<0.45: "dark gray"
            case ..<0.8: "gray"
            default: "white"
            }
        }
        var hue = high == red ? (green - blue) / range : high == green ? 2 + (blue - red) / range : 4 + (red - green) / range
        hue = (hue * 60 + 360).truncatingRemainder(dividingBy: 360)
        let isDark = high < 0.42, isPale = high > 0.7 && saturation < 0.35
        switch hue {
        case ..<16, 345...: return isDark ? "dark red" : isPale ? "pink" : "red"
        case ..<42: return isPale ? "cream" : high < 0.65 ? (isDark ? "dark brown" : "brown") : "orange"
        case ..<70: return isPale ? "cream" : isDark ? "olive" : "yellow"
        case ..<165: return isDark ? "dark green" : isPale ? "mint green" : "green"
        case ..<195: return isDark ? "dark teal" : "teal"
        case ..<255: return isDark ? "navy blue" : isPale ? "pale blue" : "blue"
        case ..<295: return isPale ? "lavender" : isDark ? "dark purple" : "purple"
        default: return isPale ? "pink" : isDark ? "dark purple" : "magenta"
        }
    }
}

/// 純色背景的去背：從四邊往內把跟背景同色的像素變透明，碰到主體的輪廓就停。
enum PlainBackground {
    static func remove(from image: CGImage, tolerance: Int = 26) -> CGImage? {
        let width = image.width, height = image.height
        guard width > 8, height > 8, let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let raw = context.data else { return nil }
        let pixels = raw.bindMemory(to: UInt8.self, capacity: width * height * 4)

        // 背景色：四個角落的平均
        var base = [0, 0, 0]
        let corners = [0, width - 1, (height - 1) * width, height * width - 1]
        for corner in corners { for c in 0..<3 { base[c] += Int(pixels[corner * 4 + c]) } }
        for c in 0..<3 { base[c] /= corners.count }
        let baseLight = base.reduce(0, +) / 3
        func isBackground(_ index: Int) -> Bool {
            let rgb = (0..<3).map { Int(pixels[index * 4 + $0]) }
            if (0..<3).allSatisfy({ abs(rgb[$0] - base[$0]) <= tolerance }) { return true }
            // 地上的淡影子：幾乎沒有顏色、只比背景暗一點
            let light = rgb.reduce(0, +) / 3
            return rgb.max()! - rgb.min()! <= 30 && light < baseLight && light > baseLight * 3 / 4
        }

        var clear = [Bool](repeating: false, count: width * height)
        var queue: [Int] = []
        func visit(_ index: Int) {
            guard !clear[index], isBackground(index) else { return }
            clear[index] = true
            queue.append(index)
        }
        for x in 0..<width { visit(x); visit((height - 1) * width + x) }
        for y in 0..<height { visit(y * width); visit(y * width + width - 1) }
        while let index = queue.popLast() {
            let x = index % width
            if x > 0 { visit(index - 1) }
            if x < width - 1 { visit(index + 1) }
            if index >= width { visit(index - width) }
            if index < width * (height - 1) { visit(index + width) }
        }

        // 被主體圍住的洞（提把中間）：顏色幾乎和背景一樣、面積又夠大才挖掉，不會挖到眼睛的反光
        let holeSize = width * height / 400
        var seen = clear
        for start in 0..<(width * height) where !seen[start] {
            var hole: [Int] = [], stack = [start]
            seen[start] = true
            while let index = stack.popLast() {
                guard (0..<3).allSatisfy({ abs(Int(pixels[index * 4 + $0]) - base[$0]) <= 12 }) else { continue }
                hole.append(index)
                let x = index % width
                for next in [x > 0 ? index - 1 : -1, x < width - 1 ? index + 1 : -1, index - width, index + width]
                where next >= 0 && next < width * height && !seen[next] {
                    seen[next] = true
                    stack.append(next)
                }
            }
            if hole.count >= holeSize { for index in hole { clear[index] = true } }
        }

        var minX = width, maxX = -1, minY = height, maxY = -1
        for index in 0..<(width * height) {
            if clear[index] {
                for c in 0..<4 { pixels[index * 4 + c] = 0 }
            } else {
                minX = min(minX, index % width); maxX = max(maxX, index % width)
                minY = min(minY, index / width); maxY = max(maxY, index / width)
            }
        }
        // 整張都是背景，或根本沒有背景：當作失敗
        guard maxX > minX, maxY > minY, clear.contains(true) else { return nil }
        return context.makeImage()?.cropping(to: CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1))
    }
}
