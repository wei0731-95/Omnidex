import Testing
import UIKit
@testable import Omnidex

struct GPUPainterTests {
    @Test(arguments: [
        ("192.168.1.20", "http://192.168.1.20:8188"),
        (" 192.168.1.20:7000 ", "http://192.168.1.20:7000"),
        ("http://my-pc.local/", "http://my-pc.local:8188"),
        ("100.101.102.103", "http://100.101.102.103:8188"),
        ("gaming-pc", "http://gaming-pc:8188"),
    ])
    func acceptsHomeAddresses(input: String, expected: String) {
        #expect(GPUPainter.baseURL(from: input)?.absoluteString == expected)
    }

    /// 連線沒有加密，不能把照片送上公開網路
    @Test(arguments: ["8.8.8.8", "example.com", "http://comfy.example.com:8188", "100.200.1.1", "172.32.0.1", "ftp://192.168.1.20", "", "192.168.1.999"])
    func rejectsPublicOrBrokenAddresses(input: String) {
        #expect(GPUPainter.baseURL(from: input) == nil)
    }

    @Test func dropsCredentialsAndPaths() {
        #expect(GPUPainter.baseURL(from: "http://user:pass@192.168.1.20:8188/view?x=1#a")?.absoluteString == "http://192.168.1.20:8188")
    }

    @Test func readsTheGPUName() {
        #expect(GPUPainter.gpuName("cuda:0 NVIDIA GeForce RTX 3070 : cudaMallocAsync") == "NVIDIA GeForce RTX 3070")
        #expect(GPUPainter.gpuName("") == "GPU")
    }

    @Test func prefersTurboThenSDXL() {
        let model = GPUPainter.pickModel(
            unets: ["z-image-Q6_K.gguf", "z-image-turbo-Q6_K.gguf"], clips: ["qwen_3_4b.safetensors"], vaes: ["zimage_ae.safetensors", "taesd"], checkpoints: ["sdxl.safetensors"]
        )
        #expect(model == .zImage(unet: "z-image-turbo-Q6_K.gguf", clip: "qwen_3_4b.safetensors", vae: "zimage_ae.safetensors"))
        // 少了文字編碼器就不能用 Z-Image
        #expect(GPUPainter.pickModel(unets: ["z-image-turbo.gguf"], clips: [], vaes: ["ae.safetensors"], checkpoints: ["sd15.ckpt", "juggernautXL.safetensors"]) == .checkpoint("juggernautXL.safetensors"))
        #expect(GPUPainter.pickModel(unets: [], clips: [], vaes: [], checkpoints: []) == nil)
    }

    private func request(_ object: String?, _ strength: GPUPainter.Strength = .balanced) -> GPUPainter.Request {
        .init(image: Data(), object: object, element: .fire, stage: 0, strength: strength)
    }

    @Test func unknownObjectsKeepMoreOfThePhoto() {
        #expect(GPUPainter.denoise(request(nil)) < GPUPainter.denoise(request("kettle")))
        #expect(GPUPainter.denoise(request("kettle", .faithful)) < GPUPainter.denoise(request("kettle", .creative)))
        #expect(LabelNames.promptName(LabelNames.mysteryObject) == nil)
        #expect(LabelNames.promptName("coffee_mug") == "coffee mug")
    }

    @Test func promptMentionsObjectAndColours() {
        let text = GPUPainter.prompt(object: "kettle", colors: ["dark green", "black"], element: .water, stage: 0)
        #expect(text.contains("this kettle") && text.contains("dark green and black") && text.contains("water"))
        #expect(!text.contains("evolved"))
        #expect(GPUPainter.prompt(object: nil, colors: [], element: .water, stage: 1).contains("evolved"))
    }

    /// 流程裡每個節點接的線都要指到存在的節點，而且能轉成 JSON
    @Test(arguments: [
        GPUPainter.Model.zImage(unet: "z-image-turbo.gguf", clip: "qwen.safetensors", vae: "ae.safetensors"),
        .zImage(unet: "z_image.safetensors", clip: "qwen.safetensors", vae: "ae.safetensors"),
        .checkpoint("sdxl.safetensors"),
    ])
    func workflowIsWired(model: GPUPainter.Model) throws {
        let graph = GPUPainter.workflow(model, imageName: "photo.png", request: request("kettle"), colors: ["red"], seed: 1)
        #expect(JSONSerialization.isValidJSONObject(graph))
        for (_, node) in graph {
            let inputs = try #require((node as? [String: Any])?["inputs"] as? [String: Any])
            for case let link as [Any] in inputs.values {
                #expect(graph[try #require(link.first as? String)] != nil)
            }
        }
        #expect(((graph["photo"] as? [String: Any])?["inputs"] as? [String: Any])?["image"] as? String == "photo.png [temp]")
    }

    // MARK: 圖片處理

    private func picture(background: UIColor, shape: UIColor?, size: CGFloat = 100) -> CGImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: size, height: size), format: format).image { context in
            background.setFill()
            context.fill(CGRect(x: 0, y: 0, width: size, height: size))
            if let shape {
                shape.setFill()
                context.fill(CGRect(x: 30, y: 20, width: 40, height: 60))
            }
        }.cgImage!
    }

    @Test func plainBackgroundIsRemovedAndCropped() throws {
        let gray = UIColor(white: 0.89, alpha: 1)
        let cut = try #require(PlainBackground.remove(from: picture(background: gray, shape: .red)))
        #expect(cut.width == 40 && cut.height == 60)
        // 整張都是背景時算失敗，不要存一張空白圖
        #expect(PlainBackground.remove(from: picture(background: gray, shape: nil)) == nil)
    }

    /// 水壺提把中間的洞也要挖空，但裡面的主體不能被挖掉
    @Test func enclosedHolesAreCleared() throws {
        let gray = UIColor(white: 0.89, alpha: 1)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let ring = UIGraphicsImageRenderer(size: CGSize(width: 100, height: 100), format: format).image { context in
            gray.setFill(); context.fill(CGRect(x: 0, y: 0, width: 100, height: 100))
            UIColor.red.setFill(); context.fill(CGRect(x: 20, y: 20, width: 60, height: 60))
            gray.setFill(); context.fill(CGRect(x: 40, y: 40, width: 20, height: 20))
        }.cgImage!
        let cut = try #require(PlainBackground.remove(from: ring))
        var pixel = [UInt8](repeating: 9, count: 4)
        func alpha(_ x: Int, _ y: Int) -> UInt8 {
            let context = CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            context.clear(CGRect(x: 0, y: 0, width: 1, height: 1))
            context.draw(cut, in: CGRect(x: -x, y: -y, width: cut.width, height: cut.height))
            return pixel[3]
        }
        #expect(alpha(30, 30) == 0)
        #expect(alpha(5, 5) == 255)
    }

    @Test func darkColoursKeepTheirHue() {
        #expect(ColorNames.name(red: 0.2, green: 0.27, blue: 0.18) == "dark green")
        #expect(ColorNames.name(red: 0.1, green: 0.1, blue: 0.1) == "black")
        #expect(ColorNames.name(red: 0.95, green: 0.95, blue: 0.93) == "white")
        #expect(ColorNames.name(red: 0.8, green: 0.15, blue: 0.2) == "red")
    }

    @Test func findsDominantColours() throws {
        let data = try #require(UIImage(cgImage: picture(background: UIColor(red: 0.18, green: 0.3, blue: 0.19, alpha: 1), shape: .white)).pngData())
        #expect(ColorNames.dominant(in: data) == ["dark green", "white"])
    }

    @Test func canvasIsASquare() throws {
        let data = try #require(UIImage(cgImage: picture(background: .blue, shape: nil)).pngData())
        let canvas = try #require(GPUPainter.canvas(from: data, side: 256).flatMap(UIImage.init(data:)))
        #expect(canvas.size == CGSize(width: 256, height: 256))
    }
}

struct ArtSourceTests {
    private func monster(art: Data? = nil, cutout: Data? = nil, asset: String? = nil) -> Monster {
        let monster = Monster(
            dexNumber: 1, name: "測試", species: "", dexDescription: "", sourceLabel: "mug", sourceName: "", material: .metal, element: .fire,
            rarity: .common, rarityScore: 1, isShiny: false, stats: MonsterStats(hp: 1, attack: 1, defense: 1, speed: 1), skills: [],
            artImage: art, cutoutImage: cutout, photo: nil, capturedAt: .now, latitude: nil, longitude: nil
        )
        monster.artAssetName = asset
        return monster
    }

    /// 舊資料沒有選過：順序和以前一樣（插圖 > 內建素材 > 照片）
    @Test func oldMonstersLookTheSame() {
        let art = Data([1]), cutout = Data([2])
        #expect(monster(art: art, cutout: cutout).activeImageData == art)
        #expect(monster(cutout: cutout).activeImageData == cutout)
        let demo = monster(asset: "demo_mug")
        #expect(demo.activeImageData == nil && demo.activeAssetName == "demo_mug")
    }

    @Test func switchingPicksTheRightImage() {
        let art = Data([1]), cutout = Data([2]), gpu = Data([3])
        let m = monster(art: art, cutout: cutout)
        #expect(!m.hasArt(.gpu))
        // 選了沒有的圖要退回預設，不能變成空白
        m.artSource = .gpu
        #expect(m.activeImageData == art)
        m.gpuArtImage = gpu
        #expect(m.activeImageData == gpu)
        m.artSource = .photo
        #expect(m.activeImageData == cutout)
        m.artSource = .illustration
        #expect(m.activeImageData == art)
    }
}
