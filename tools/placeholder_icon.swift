// 產生暫用 App 圖示（之後會被 Gemini 圖示取代）
import AppKit

let size = 1024
let path = CommandLine.arguments[1]
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
let s = CGFloat(size)

let bg = CGGradient(colorsSpace: space, colors: [
    CGColor(srgbRed: 0.10, green: 0.07, blue: 0.28, alpha: 1),
    CGColor(srgbRed: 0.035, green: 0.05, blue: 0.14, alpha: 1)
] as CFArray, locations: [0, 1])!
ctx.drawLinearGradient(bg, start: CGPoint(x: 0, y: s), end: CGPoint(x: s, y: 0), options: [])

// 星點
srand48(7)
for _ in 0..<70 {
    let r = CGFloat(drand48() * 3 + 1)
    ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: CGFloat(drand48() * 0.6 + 0.2)))
    ctx.fillEllipse(in: CGRect(x: CGFloat(drand48()) * s, y: CGFloat(drand48()) * s, width: r, height: r))
}

// 金色光暈
let glow = CGGradient(colorsSpace: space, colors: [
    CGColor(srgbRed: 1, green: 0.85, blue: 0.45, alpha: 0.55),
    CGColor(srgbRed: 1, green: 0.72, blue: 0.29, alpha: 0)
] as CFArray, locations: [0, 1])!
ctx.drawRadialGradient(glow, startCenter: CGPoint(x: s/2, y: s/2), startRadius: 0, endCenter: CGPoint(x: s/2, y: s/2), endRadius: s * 0.48, options: [])

// 金環
ctx.setStrokeColor(CGColor(srgbRed: 0.95, green: 0.72, blue: 0.29, alpha: 1))
ctx.setLineWidth(26)
ctx.strokeEllipse(in: CGRect(x: s*0.2, y: s*0.2, width: s*0.6, height: s*0.6))
ctx.setLineWidth(8)
ctx.strokeEllipse(in: CGRect(x: s*0.255, y: s*0.255, width: s*0.49, height: s*0.49))

// 四角星
func star(cx: CGFloat, cy: CGFloat, r: CGFloat) {
    ctx.move(to: CGPoint(x: cx, y: cy + r))
    ctx.addQuadCurve(to: CGPoint(x: cx + r, y: cy), control: CGPoint(x: cx + r*0.12, y: cy + r*0.12))
    ctx.addQuadCurve(to: CGPoint(x: cx, y: cy - r), control: CGPoint(x: cx + r*0.12, y: cy - r*0.12))
    ctx.addQuadCurve(to: CGPoint(x: cx - r, y: cy), control: CGPoint(x: cx - r*0.12, y: cy - r*0.12))
    ctx.addQuadCurve(to: CGPoint(x: cx, y: cy + r), control: CGPoint(x: cx - r*0.12, y: cy + r*0.12))
    ctx.closePath()
}
ctx.setFillColor(CGColor(srgbRed: 1, green: 0.93, blue: 0.7, alpha: 1))
star(cx: s/2, cy: s/2, r: s*0.2)
ctx.fillPath()
ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.9))
star(cx: s*0.66, cy: s*0.66, r: s*0.05)
ctx.fillPath()

let image = ctx.makeImage()!
let rep = NSBitmapImageRep(cgImage: image)
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
print("wrote \(path)")
