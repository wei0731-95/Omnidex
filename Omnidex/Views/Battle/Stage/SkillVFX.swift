import SwiftUI

/// 正在播放的一個特效。`side` 是特效發生的那一邊。
struct ActiveVFX: Identifiable {
    enum Kind {
        case cast(Element)
        case projectile(Element, ultimate: Bool)
        case impact(Element?, force: Double, critical: Bool, ultimate: Bool)
        /// 紙木連擊的第幾道斬痕
        case slash(Int)
        case material(Material)
        case shield
        /// 光球從對手流回自己（吸取、寄生、聖光）
        case flow(Color)
        case heal, cleanse, charge, ready, defeat
        case statusBurst(StatusKind)
        case entry(Element)
    }

    let id = UUID()
    var kind: Kind
    var side: BattleSide
    var start: Double
    var duration: Double
    var seed: UInt64

    static func travelTime(_ element: Element) -> Double {
        switch element {
        case .fire: 0.34
        case .water: 0.36
        case .thunder: 0.26
        case .wind: 0.32
        case .light: 0.36
        case .dark: 0.42
        }
    }
}

/// 特效畫布：蓋在戰場上，比戰場大一圈，閃電才能從畫面外劈下來。
struct VFXCanvas: View {
    let director: BattleDirector
    private let inset = EdgeInsets(top: 220, leading: 24, bottom: 160, trailing: 24)

    var body: some View {
        let effects = director.effects
        // 沒有特效就停住，不會一直重畫空白畫布
        TimelineView(.animation(paused: effects.isEmpty)) { timeline in
            Canvas { context, _ in
                let now = director.stageTime(at: timeline.date)
                let layout = director.layout
                let density = director.isReduced ? 0.4 : 1.0
                for effect in effects {
                    let age = now - effect.start
                    guard age >= 0, age < effect.duration else { continue }
                    var layer = context
                    layer.translateBy(x: inset.leading, y: inset.top)
                    var painter = VFXPainter(
                        ctx: layer, source: layout.center(effect.side.other), target: layout.center(effect.side),
                        unit: layout.spriteSize(effect.side) / 2, t: age / effect.duration, age: age,
                        seed: effect.seed, density: density, facing: effect.side == .player ? 1 : -1
                    )
                    painter.draw(effect.kind)
                }
            }
        }
        .padding(.top, -inset.top)
        .padding(.bottom, -inset.bottom)
        .padding(.horizontal, -inset.leading)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// 所有特效的畫法。全部用程式畫，粒子的位置由種子算出來，所以命中停頓時真的會整格定住。
struct VFXPainter {
    var ctx: GraphicsContext
    /// 出招的一方
    let source: CGPoint
    /// 特效發生的位置
    let target: CGPoint
    /// 物靈的半徑
    let unit: CGFloat
    /// 進度 0…1 與經過秒數
    let t: Double
    let age: Double
    let seed: UInt64
    let density: Double
    let facing: Double

    mutating func draw(_ kind: ActiveVFX.Kind) {
        ctx.blendMode = .plusLighter
        switch kind {
        case .cast(let element): cast(element)
        case .projectile(let element, let ultimate): projectile(element, scale: ultimate ? 1.7 : 1)
        case .impact(let element, let force, let critical, let ultimate): impact(element, force: force, critical: critical, ultimate: ultimate)
        case .slash(let index): slashMark(index)
        case .material(let material): technique(material)
        case .shield: shield()
        case .flow(let color): flow(color)
        case .heal: heal()
        case .cleanse: cleanse()
        case .charge: charge()
        case .ready: ready()
        case .defeat: defeat()
        case .statusBurst(let status): statusBurst(status)
        case .entry(let element): entry(element)
        }
    }

    // MARK: 工具

    /// 由種子決定的亂數：同一顆粒子每一格都拿到同樣的值
    private func rnd(_ index: Int) -> Double {
        var z = seed &+ UInt64(truncatingIfNeeded: index &+ 1) &* 0x9E37_79B9_7F4A_7C15
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        z ^= z >> 31
        return Double(z >> 11) / 9_007_199_254_740_992
    }

    private func count(_ base: Int) -> Int { max(3, Int(Double(base) * density)) }
    private func easeOut(_ x: Double) -> Double { 1 - pow(1 - min(1, max(0, x)), 3) }
    private func easeIn(_ x: Double) -> Double { pow(min(1, max(0, x)), 2) }
    /// 把整段進度切出 a…b 這一段，換成 0…1
    private func span(_ a: Double, _ b: Double) -> Double { min(1, max(0, (t - a) / (b - a))) }
    /// 中間最亮、頭尾淡掉
    private func bell(_ x: Double) -> Double { sin(min(1, max(0, x)) * .pi) }

    private func polar(_ center: CGPoint, _ angle: Double, _ radius: Double) -> CGPoint {
        CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
    }

    /// 出招方到目標的弧線
    private func arc(_ p: Double, lift: Double = 70) -> CGPoint {
        let control = CGPoint(x: (source.x + target.x) / 2, y: (source.y + target.y) / 2 - lift)
        let q = 1 - p
        return CGPoint(
            x: q * q * source.x + 2 * q * p * control.x + p * p * target.x,
            y: q * q * source.y + 2 * q * p * control.y + p * p * target.y
        )
    }

    private var ground: CGPoint { CGPoint(x: target.x, y: target.y + unit * 0.82) }

    private func dot(_ p: CGPoint, _ radius: Double, _ color: Color, _ opacity: Double = 1) {
        guard radius > 0.2, opacity > 0.01 else { return }
        ctx.fill(Path(ellipseIn: CGRect(x: p.x - radius, y: p.y - radius, width: radius * 2, height: radius * 2)), with: .color(color.opacity(opacity)))
    }

    /// 柔邊光暈（放射漸層，不用即時模糊）
    private func glow(_ p: CGPoint, _ radius: Double, _ color: Color, _ opacity: Double = 1) {
        guard radius > 0.5, opacity > 0.01 else { return }
        let rect = CGRect(x: p.x - radius, y: p.y - radius, width: radius * 2, height: radius * 2)
        ctx.fill(Path(ellipseIn: rect), with: .radialGradient(
            Gradient(colors: [color.opacity(opacity), color.opacity(opacity * 0.35), color.opacity(0)]),
            center: p, startRadius: 0, endRadius: radius
        ))
    }

    private func ring(_ p: CGPoint, _ radius: Double, _ width: Double, _ color: Color, _ opacity: Double, squash: Double = 1) {
        guard radius > 0.5, width > 0.1, opacity > 0.01 else { return }
        let rect = CGRect(x: p.x - radius, y: p.y - radius * squash, width: radius * 2, height: radius * 2 * squash)
        ctx.stroke(Path(ellipseIn: rect), with: .color(color.opacity(opacity)), lineWidth: width)
    }

    private func line(_ a: CGPoint, _ b: CGPoint, _ width: Double, _ color: Color, _ opacity: Double) {
        guard width > 0.1, opacity > 0.01 else { return }
        var path = Path()
        path.move(to: a)
        path.addLine(to: b)
        ctx.stroke(path, with: .color(color.opacity(opacity)), style: StrokeStyle(lineWidth: width, lineCap: .round))
    }

    /// 尖刺星芒（命中點）
    private func burst(_ p: CGPoint, spikes: Int, inner: Double, outer: Double, rotation: Double, _ color: Color, _ opacity: Double) {
        guard outer > 1, opacity > 0.01 else { return }
        var path = Path()
        for i in 0..<(spikes * 2) {
            let angle = rotation + Double(i) / Double(spikes * 2) * .pi * 2
            let long = i.isMultiple(of: 2)
            let radius = long ? outer * (0.6 + rnd(900 + i) * 0.5) : inner
            let point = polar(p, angle, radius)
            if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        ctx.fill(path, with: .color(color.opacity(opacity)))
    }

    /// 兩頭尖、中間寬的斬痕
    private func slash(_ p: CGPoint, length: Double, angle: Double, width: Double, _ color: Color, _ opacity: Double, reveal: Double = 1) {
        guard length > 1, width > 0.2, opacity > 0.01 else { return }
        let a = polar(p, angle, -length / 2)
        let b = polar(p, angle, -length / 2 + length * reveal)
        let mid = CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
        func blade(_ w: Double) -> Path {
            var path = Path()
            path.move(to: a)
            path.addQuadCurve(to: b, control: polar(mid, angle + .pi / 2, w))
            path.addQuadCurve(to: a, control: polar(mid, angle - .pi / 2, w * 0.4))
            return path
        }
        ctx.fill(blade(width * 2.4), with: .color(color.opacity(opacity * 0.35)))
        ctx.fill(blade(width), with: .color(color.opacity(opacity)))
        ctx.fill(blade(width * 0.45), with: .color(.white.opacity(opacity)))
    }

    /// 新月形風刃
    private func crescent(_ p: CGPoint, radius: Double, angle: Double, _ color: Color, _ opacity: Double) {
        var path = Path()
        path.addArc(center: p, radius: radius, startAngle: .radians(angle - 1.25), endAngle: .radians(angle + 1.25), clockwise: false)
        let back = polar(p, angle, -radius * 0.42)
        path.addArc(center: back, radius: radius * 1.12, startAngle: .radians(angle + 0.98), endAngle: .radians(angle - 0.98), clockwise: true)
        path.closeSubpath()
        ctx.fill(path, with: .color(color.opacity(opacity)))
        ctx.stroke(path, with: .color(.white.opacity(opacity * 0.7)), lineWidth: 1)
    }

    /// 鋸齒閃電：外層光暈、中層元素色、內層白芯
    private func bolt(from a: CGPoint, to b: CGPoint, jitter: Double, width: Double, _ color: Color, _ opacity: Double, key: Int, branches: Int = 0) {
        guard opacity > 0.01 else { return }
        let steps = 11
        let dx = b.x - a.x, dy = b.y - a.y
        let length = max(1, hypot(dx, dy))
        let nx = -dy / length, ny = dx / length
        var points: [CGPoint] = []
        for i in 0...steps {
            let p = Double(i) / Double(steps)
            let sway = (rnd(key + i) - 0.5) * 2 * jitter * bell(p * 0.9 + 0.05)
            points.append(CGPoint(x: a.x + dx * p + nx * sway, y: a.y + dy * p + ny * sway))
        }
        var path = Path()
        path.addLines(points)
        let join = { (w: Double) in StrokeStyle(lineWidth: w, lineCap: .round, lineJoin: .round) }
        ctx.stroke(path, with: .color(color.opacity(opacity * 0.18)), style: join(width * 6))
        ctx.stroke(path, with: .color(color.opacity(opacity * 0.6)), style: join(width * 2.4))
        ctx.stroke(path, with: .color(.white.opacity(opacity)), style: join(width))
        for i in 0..<branches {
            let from = points[2 + (i * 3 + Int(rnd(key + 70 + i) * 3)) % (steps - 3)]
            let angle = atan2(dy, dx) + (rnd(key + 80 + i) - 0.5) * 2.2
            let end = polar(from, angle, length * (0.12 + rnd(key + 90 + i) * 0.16))
            bolt(from: from, to: end, jitter: jitter * 0.5, width: width * 0.45, color, opacity * 0.8, key: key + 100 + i * 20)
        }
    }

    /// 從中心噴出去、受重力影響的粒子
    private func spray(
        _ base: Int, from p: CGPoint, speed: ClosedRange<Double>, gravity: Double, key: Int,
        angle: Double = 0, spread: Double = .pi * 2, body: (Int, CGPoint, Double, Double) -> Void
    ) {
        for i in 0..<count(base) {
            let direction = angle + (rnd(key + i * 5) - 0.5) * spread
            let velocity = speed.lowerBound + rnd(key + i * 5 + 1) * (speed.upperBound - speed.lowerBound)
            // 一出來很快、馬上被空氣拖慢，看起來才有爆發力
            let distance = velocity * (1 - exp(-4.5 * age)) / 4.5
            let point = CGPoint(x: p.x + cos(direction) * distance, y: p.y + sin(direction) * distance + gravity * age * age / 2)
            body(i, point, direction, rnd(key + i * 5 + 2))
        }
    }

    private func leaf(_ p: CGPoint, size: Double, angle: Double, _ color: Color, _ opacity: Double) {
        let a = polar(p, angle, -size), b = polar(p, angle, size)
        var path = Path()
        path.move(to: a)
        path.addQuadCurve(to: b, control: polar(p, angle + .pi / 2, size * 0.9))
        path.addQuadCurve(to: a, control: polar(p, angle - .pi / 2, size * 0.9))
        ctx.fill(path, with: .color(color.opacity(opacity)))
    }

    private func hexagon(_ p: CGPoint, _ radius: Double, rotation: Double = 0) -> Path {
        var path = Path()
        for i in 0..<6 {
            let point = polar(p, rotation + Double(i) / 6 * .pi * 2, radius)
            if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        return path
    }

    // MARK: 出招前的聚氣

    private func cast(_ element: Element) {
        let color = element.color
        glow(target, unit * (0.7 + 0.5 * t), color, 0.5 * bell(t))
        ring(ground, unit * (1.15 - 0.4 * t), 2.5, color, 0.8 * bell(t), squash: 0.28)
        for i in 0..<count(18) {
            let delay = rnd(i) * 0.4
            let p = min(1, max(0, (t - delay) / 0.6))
            guard p > 0, p < 1 else { continue }
            let angle = rnd(i + 40) * .pi * 2 + p * 1.6
            dot(polar(target, angle, unit * 1.35 * (1 - easeIn(p))), 1.5 + rnd(i + 80) * 2.5, i.isMultiple(of: 3) ? .white : color, bell(p))
        }
    }

    // MARK: 飛行

    private func projectile(_ element: Element, scale: Double) {
        let color = element.color
        switch element {
        case .fire:
            let p = easeIn(t) * 0.6 + t * 0.4
            for k in 0..<count(26) {
                let back = p - Double(k) * 0.016
                guard back > 0 else { break }
                let fade = 1 - Double(k) / 26
                let wobble = CGPoint(x: (rnd(k) - 0.5) * 16 * (1 - fade), y: (rnd(k + 50) - 0.5) * 16 * (1 - fade))
                let point = arc(back)
                dot(CGPoint(x: point.x + wobble.x, y: point.y + wobble.y), (3 + 11 * fade) * scale,
                    k < 6 ? Color(hex: 0xFFE08A) : k < 14 ? color : Color(hex: 0xC8321E), 0.5 * fade)
            }
            let head = arc(p)
            glow(head, 46 * scale, color, 0.8)
            dot(head, 13 * scale, Color(hex: 0xFFD27A), 0.95)
            dot(head, 7 * scale, .white)

        case .water:
            let head = min(1, t * 1.15), tail = max(0, t * 1.15 - 0.5)
            var path = Path()
            for k in 0...22 {
                let q = tail + (head - tail) * Double(k) / 22
                var point = arc(q, lift: 46)
                point.y += sin(q * 15 - age * 34) * 7 * scale
                if k == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            let style = { (w: Double) in StrokeStyle(lineWidth: w * scale, lineCap: .round, lineJoin: .round) }
            ctx.stroke(path, with: .color(color.opacity(0.25)), style: style(30))
            ctx.stroke(path, with: .color(color.opacity(0.7)), style: style(15))
            ctx.stroke(path, with: .color(Color(hex: 0xCDEBFF).opacity(0.9)), style: style(6))
            for i in 0..<count(16) {
                let q = tail + (head - tail) * rnd(i)
                let point = arc(q, lift: 46)
                dot(CGPoint(x: point.x + (rnd(i + 20) - 0.5) * 34, y: point.y + (rnd(i + 40) - 0.5) * 34), 1.5 + rnd(i + 60) * 3, Color(hex: 0xBFE4FF), 0.8)
            }

        case .thunder:
            // 主雷劈下來之前的預兆：地上的電圈和細小的先導閃電
            ring(ground, unit * (1.3 - 0.5 * t), 3, color, t, squash: 0.28)
            let frame = Int(age / 0.045)
            for i in 0..<(density < 1 ? 1 : 3) {
                let x = target.x + (rnd(frame * 31 + i) - 0.5) * unit * 2.2
                bolt(from: CGPoint(x: x, y: target.y - 330), to: CGPoint(x: target.x + (x - target.x) * 0.3, y: target.y - unit * 0.4),
                     jitter: 26, width: 1.1 * scale, color, 0.55 * t, key: frame * 53 + i * 200)
            }
            glow(CGPoint(x: target.x, y: target.y - 300), 160 * scale, color, 0.5 * t)

        case .wind:
            for i in 0..<3 {
                let p = min(1, max(0, (t - Double(i) * 0.13) / 0.74))
                guard p > 0, p < 1 else { continue }
                let lane = Double(i - 1) * 26
                var point = arc(p, lift: 30 + lane)
                point.x += lane * 0.3
                let angle = atan2(target.y - source.y, target.x - source.x)
                crescent(point, radius: 25 * scale, angle: angle, color, 0.85)
                for k in 1..<6 {
                    let back = arc(max(0, p - Double(k) * 0.035), lift: 30 + lane)
                    crescent(back, radius: (25 - Double(k) * 2.5) * scale, angle: angle, color, 0.22 - Double(k) * 0.035)
                }
            }

        case .light:
            ring(ground, unit * 1.25 * easeOut(t), 2.5, color, 0.9, squash: 0.28)
            ring(ground, unit * 0.85 * easeOut(t), 1.5, .white, 0.7, squash: 0.28)
            let width = 3 + 9 * easeIn(t) * scale
            let top = CGPoint(x: target.x, y: target.y - 340)
            line(top, ground, width * 2.6, color, 0.2 * t)
            line(top, ground, width, .white, 0.55 * t)
            for i in 0..<count(14) {
                let y = ground.y - (rnd(i) * 260 + age * 120).truncatingRemainder(dividingBy: 260)
                dot(CGPoint(x: target.x + (rnd(i + 30) - 0.5) * unit * 1.5, y: y), 1 + rnd(i + 60) * 2.4, Color(hex: 0xFFF3CF), t * 0.9)
            }

        case .dark:
            let p = easeOut(t) * 0.5 + t * 0.5
            let head = arc(p, lift: 34)
            let radius = (14 + 12 * t) * scale
            for k in 1..<count(16) {
                let point = arc(max(0, p - Double(k) * 0.022), lift: 34)
                glow(CGPoint(x: point.x + sin(age * 18 + Double(k)) * 7, y: point.y), radius * (1.3 - Double(k) * 0.06), color, 0.26)
            }
            glow(head, radius * 2.8, color, 0.75)
            var solid = ctx
            solid.blendMode = .normal
            solid.fill(Path(ellipseIn: CGRect(x: head.x - radius, y: head.y - radius, width: radius * 2, height: radius * 2)), with: .color(Color(hex: 0x12062B)))
            ring(head, radius, 2.5, Color(hex: 0xE3CCFF), 0.95)
            for i in 0..<count(10) {
                let angle = Double(i) / 10 * .pi * 2 + age * 13
                dot(polar(head, angle, radius * (1.5 + 0.5 * sin(age * 9 + Double(i)))), 2.2, color, 0.9)
            }
        }
    }

    // MARK: 命中

    private mutating func impact(_ element: Element?, force: Double, critical: Bool, ultimate: Bool) {
        let color = element?.color ?? Theme.goldLight
        let size = Double(unit) * (0.75 + force * 0.65) * (ultimate ? 1.7 : 1)
        // 前三成時間：白色星芒＋衝擊環，命中感的主角
        let snap = span(0, ultimate ? 0.3 : 0.36)
        if snap < 1 {
            let fade = 1 - easeIn(snap)
            glow(target, size * (1.1 + 0.9 * snap), color, 0.95 * fade)
            burst(target, spikes: critical || ultimate ? 13 : 9, inner: size * 0.22 * fade, outer: size * (0.75 + 0.75 * easeOut(snap)), rotation: rnd(1) * 3, color, 0.8 * fade)
            burst(target, spikes: critical || ultimate ? 13 : 9, inner: size * 0.14 * fade, outer: size * (0.5 + 0.5 * easeOut(snap)), rotation: rnd(1) * 3, .white, fade)
        }
        let wave = easeOut(span(0, 0.55))
        ring(target, size * 1.7 * wave, 9 * (1 - wave), color, 1 - wave)
        if critical || ultimate {
            let cross = 1 - easeIn(span(0, 0.4))
            slash(target, length: size * 4.2 * easeOut(span(0, 0.15)), angle: -0.55, width: 9 * cross, Color(hex: 0xFFB45E), cross)
            slash(target, length: size * 3.2 * easeOut(span(0.04, 0.2)), angle: 0.85, width: 6 * cross, Color(hex: 0xFFB45E), cross)
            let second = easeOut(span(0.1, 0.8))
            ring(target, size * 2.4 * second, 5 * (1 - second), .white, 0.8 * (1 - second))
        }
        guard let element else {
            spray(12, from: target, speed: 260...620, gravity: 0, key: 200) { _, p, angle, r in
                line(p, polar(p, angle, (10 + 16 * r) * (1 - t)), 2.6 * (1 - t), r > 0.5 ? .white : color, 1 - t)
            }
            return
        }
        let boost = ultimate ? 1.7 : 1.0
        switch element {
        case .fire: fireBlast(size: size, boost: boost)
        case .water: waterSplash(size: size, boost: boost)
        case .thunder: thunderStrike(size: size, boost: boost)
        case .wind: windCut(size: size, boost: boost)
        case .light: lightPillar(size: size, boost: boost)
        case .dark: darkCollapse(size: size, boost: boost)
        }
    }

    private func fireBlast(size: Double, boost: Double) {
        let color = Element.fire.color
        // 翻滾的火雲
        for i in 0..<count(16) {
            let angle = rnd(i + 300) * .pi * 2
            let delay = rnd(i + 330) * 0.12
            let p = min(1, max(0, (t - delay) / 0.7))
            guard p > 0, p < 1 else { continue }
            var point = polar(target, angle, size * 0.95 * easeOut(p) * (0.4 + rnd(i + 360) * 0.7))
            point.y -= 38 * p * p
            let radius = size * (0.24 + rnd(i + 390) * 0.24) * (0.5 + p)
            glow(point, radius * 1.5, p < 0.3 ? Color(hex: 0xFFE9A8) : p < 0.6 ? color : Color(hex: 0x8E2415), 0.75 * (1 - p))
        }
        spray(Int(30 * boost), from: target, speed: 200...760 * boost, gravity: 240, key: 400) { _, p, _, r in
            let life = 1 - t * (0.8 + r * 0.5)
            dot(p, (1.2 + r * 2.8) * life, r > 0.6 ? Color(hex: 0xFFE9A8) : color, life)
        }
    }

    private func waterSplash(size: Double, boost: Double) {
        let color = Element.water.color
        let foam = Color(hex: 0xD6EEFF)
        for i in 0..<2 {
            let p = easeOut(span(Double(i) * 0.12, 0.7 + Double(i) * 0.15))
            ring(ground, size * 1.6 * p, 6 * (1 - p), i == 0 ? foam : color, 1 - p, squash: 0.3)
        }
        // 水柱往上炸開，再受重力落下
        spray(Int(34 * boost), from: target, speed: 260...820 * boost, gravity: 1250, key: 500, angle: -.pi / 2, spread: 2.5) { _, p, angle, r in
            let life = 1 - t
            let radius = (2 + r * 4.6) * (0.4 + life * 0.6)
            dot(p, radius, r > 0.55 ? foam : color, 0.85 * min(1, life * 1.8))
            if r > 0.6 { line(p, polar(p, angle, -radius * 3), radius * 0.7, color, 0.5 * life) }
        }
        glow(target, size * 1.2, color, 0.5 * (1 - t))
    }

    private func thunderStrike(size: Double, boost: Double) {
        let color = Element.thunder.color
        // 每 0.045 秒換一條閃電，看起來會劈啪作響
        let frame = Int(age / 0.045)
        let life = 1 - span(0.12, 0.62)
        if life > 0 {
            let flicker = rnd(frame + 600) > 0.25 ? 1.0 : 0.4
            let sky = CGPoint(x: target.x + (rnd(frame + 610) - 0.5) * 90, y: target.y - 360)
            let foot = CGPoint(x: target.x, y: target.y + unit * 0.3)
            bolt(from: sky, to: foot, jitter: 40, width: 4.2 * boost * life, color, life * flicker, key: frame * 71, branches: density < 1 ? 0 : 4)
            if boost > 1 {
                for i in 0..<3 {
                    let side = Double(i - 1) * 90 + 30
                    bolt(from: CGPoint(x: sky.x + side, y: sky.y), to: CGPoint(x: foot.x + side * 0.5, y: foot.y), jitter: 34, width: 2.6 * life, color, life * flicker, key: frame * 83 + i * 300, branches: 1)
                }
            }
        }
        for i in 0..<count(7) {
            guard rnd(frame * 7 + i) > 0.35 else { continue }
            let angle = rnd(frame * 11 + i) * .pi * 2
            bolt(from: polar(target, angle, size * 0.35), to: polar(target, angle + 0.4, size * (0.9 + rnd(i) * 0.6)), jitter: 12, width: 1.4, color, 1 - t, key: frame * 97 + i * 30)
        }
        spray(Int(20 * boost), from: target, speed: 300...900, gravity: 520, key: 700) { _, p, angle, r in
            line(p, polar(p, angle, 9 * (1 - t)), 2 * (1 - t), r > 0.5 ? .white : color, 1 - t)
        }
    }

    private func windCut(size: Double, boost: Double) {
        let color = Element.wind.color
        let cuts = boost > 1 ? 6 : 3
        for i in 0..<cuts {
            let start = Double(i) * 0.07
            let reveal = easeOut(span(start, start + 0.14))
            let fade = 1 - easeIn(span(start + 0.12, start + 0.5))
            let angle = [-0.7, 0.55, -0.1, 1.1, -1.2, 0.2][i]
            let shift = CGPoint(x: target.x + (rnd(i + 800) - 0.5) * 26, y: target.y + (rnd(i + 810) - 0.5) * 34)
            slash(shift, length: size * 2.9, angle: angle, width: 8 * fade, color, reveal > 0 ? fade : 0, reveal: reveal)
        }
        // 葉子被旋風捲起來
        for i in 0..<count(16) {
            let p = min(1, max(0, t * 1.1 - rnd(i + 820) * 0.15))
            let angle = rnd(i + 830) * .pi * 2 + p * 5
            let radius = size * (0.35 + 1.1 * p) * (0.6 + rnd(i + 840) * 0.5)
            let point = CGPoint(x: target.x + cos(angle) * radius, y: target.y + sin(angle) * radius * 0.5 - p * 70 * rnd(i + 850))
            leaf(point, size: 5 + rnd(i + 860) * 4, angle: angle * 2, i.isMultiple(of: 2) ? color : Color(hex: 0xC9F7DD), bell(p))
        }
    }

    private func lightPillar(size: Double, boost: Double) {
        let color = Element.light.color
        let open = easeOut(span(0, 0.14))
        let close = 1 - easeIn(span(0.3, 0.85))
        let width = size * 0.85 * open * (0.3 + 0.7 * close)
        let top = target.y - 380
        for (scale, alpha) in [(1.7, 0.18), (1.0, 0.35), (0.45, 0.8)] {
            let w = width * scale
            let rect = CGRect(x: target.x - w / 2, y: top, width: w, height: ground.y - top)
            ctx.fill(Path(rect), with: .linearGradient(
                Gradient(colors: [.clear, (scale < 0.5 ? Color.white : color).opacity(alpha * close), .clear]),
                startPoint: CGPoint(x: rect.minX, y: 0), endPoint: CGPoint(x: rect.maxX, y: 0)
            ))
        }
        let flare = 1 - easeIn(span(0.02, 0.6))
        slash(target, length: size * 5 * open, angle: 0, width: 7 * flare, color, flare)
        slash(target, length: size * 3.6 * open, angle: .pi / 2, width: 6 * flare, color, flare)
        ring(ground, size * 1.5 * easeOut(t), 5 * (1 - t), color, 1 - t, squash: 0.3)
        for i in 0..<count(Int(26 * boost)) {
            let rise = age * (90 + rnd(i + 900) * 190)
            let point = CGPoint(x: target.x + (rnd(i + 930) - 0.5) * size * 2, y: ground.y - rnd(i + 960) * 70 - rise)
            let twinkle = 0.5 + 0.5 * sin(age * 22 + rnd(i) * 9)
            burst(point, spikes: 4, inner: 1, outer: 4 + rnd(i + 990) * 6, rotation: 0, Color(hex: 0xFFF6DA), (1 - t) * twinkle)
        }
    }

    private func darkCollapse(size: Double, boost: Double) {
        let color = Element.dark.color
        // 先向內坍縮，再往外爆
        let pull = span(0, 0.38)
        let radius = size * 0.62 * (pull < 1 ? 1 - 0.5 * easeIn(pull) : max(0, 0.5 * (1 - span(0.38, 0.55))))
        if radius > 1 {
            var solid = ctx
            solid.blendMode = .normal
            solid.fill(Path(ellipseIn: CGRect(x: target.x - radius, y: target.y - radius, width: radius * 2, height: radius * 2)), with: .radialGradient(
                Gradient(colors: [Color(hex: 0x0A0319), Color(hex: 0x1C0B40).opacity(0.95), color.opacity(0.4)]), center: target, startRadius: 0, endRadius: radius
            ))
            ring(target, radius, 3, Color(hex: 0xE3CCFF), 0.9)
        }
        for i in 0..<count(Int(26 * boost)) {
            let angle = rnd(i + 1000) * .pi * 2 + pull * 3.4
            let distance = size * (1.9 * (1 - easeIn(pull)) + 0.25) * (0.5 + rnd(i + 1030) * 0.7)
            guard pull < 1 else { break }
            let p = polar(target, angle, distance)
            line(p, polar(target, angle - 0.28, distance * 1.18), 2.4, color, bell(pull * 0.9 + 0.1))
        }
        let out = span(0.36, 1)
        if out > 0 {
            ring(target, size * 2 * easeOut(out), 10 * (1 - out), color, 1 - out)
            glow(target, size * (0.8 + easeOut(out)), color, 0.7 * (1 - out))
            for i in 0..<count(12) {
                let angle = rnd(i + 1060) * .pi * 2
                var p = polar(target, angle, size * 1.2 * easeOut(out) * (0.5 + rnd(i + 1090) * 0.7))
                p.x += sin(age * 7 + Double(i)) * 9
                p.y -= out * 40
                glow(p, size * 0.3 * (1 - out * 0.5), color, 0.45 * (1 - out))
            }
        }
    }

    // MARK: 材質技

    private func slashMark(_ index: Int) {
        let angle = [-0.75, 0.7, -0.15, 1.35][(index - 1) % 4]
        let fade = 1 - easeIn(span(0.18, 0.8))
        slash(target, length: Double(unit) * 2.7, angle: angle, width: 9 * fade, Color(hex: 0xFFD9A0), fade, reveal: easeOut(span(0, 0.14)))
        // 飛散的紙片
        spray(7, from: target, speed: 160...480, gravity: 260, key: 40) { i, p, _, r in
            var scrap = ctx
            scrap.blendMode = .normal
            scrap.translateBy(x: p.x, y: p.y)
            scrap.rotate(by: .radians(age * (6 + r * 9) + Double(i)))
            scrap.scaleBy(x: 1, y: cos(age * 11 + r * 6))
            scrap.fill(Path(CGRect(x: -4, y: -3, width: 8, height: 6)), with: .color(Color(hex: 0xFFF4DC).opacity(1 - t)))
        }
    }

    private func technique(_ material: Material) {
        let size = Double(unit)
        switch material {
        case .metal:
            spray(18, from: target, speed: 300...820, gravity: 900, key: 60) { _, p, angle, r in
                line(p, polar(p, angle, -(8 + 12 * r) * (1 - t)), 2.2, r > 0.5 ? Color(hex: 0xFFD27A) : Color(hex: 0xFF9A4A), 1 - t)
            }

        case .fabric:
            // 絲線一圈一圈把對手纏起來
            let color = StatusKind.bind.color
            for i in 0..<5 {
                let p = easeOut(span(Double(i) * 0.09, Double(i) * 0.09 + 0.3))
                guard p > 0 else { continue }
                let y = target.y - size * 0.55 + Double(i) * size * 0.3
                let rect = CGRect(x: target.x - size * 0.8, y: y - 12, width: size * 1.6, height: 26)
                let loop = Path(ellipseIn: rect).trimmedPath(from: 0, to: p)
                let fade = 1 - easeIn(span(0.7, 1))
                ctx.stroke(loop, with: .color(color.opacity(0.3 * fade)), style: StrokeStyle(lineWidth: 9, lineCap: .round))
                ctx.stroke(loop, with: .color(Color(hex: 0xFFE8F6).opacity(0.95 * fade)), style: StrokeStyle(lineWidth: 2.6, lineCap: .round))
            }

        case .paperWood:
            break   // 用 slashMark，一段一道

        case .plastic:
            // 彈簧一樣 ㄉㄨㄞ ㄉㄨㄞ 的彈跳環
            for i in 0..<4 {
                let p = span(Double(i) * 0.12, Double(i) * 0.12 + 0.55)
                guard p > 0, p < 1 else { continue }
                let bounce = easeOut(p) + sin(p * 14) * 0.07 * (1 - p)
                ring(target, size * (0.35 + 1.25 * bounce), 7 * (1 - p), i.isMultiple(of: 2) ? Color(hex: 0x7FE7FF) : Color(hex: 0xFF9ED2), 1 - p)
            }

        case .glassCeramic:
            for i in 0..<count(22) {
                let angle = rnd(i) * .pi * 2
                let distance = (260 + rnd(i + 30) * 620) * (1 - exp(-4 * age)) / 4
                let p = CGPoint(x: target.x + cos(angle) * distance, y: target.y + sin(angle) * distance + 520 * age * age)
                let spin = age * (4 + rnd(i + 60) * 14) + rnd(i + 90) * 6
                let radius = (5 + rnd(i + 120) * 10) * (1 - t * 0.5)
                var shard = Path()
                shard.move(to: polar(p, spin, radius))
                shard.addLine(to: polar(p, spin + 2.1, radius * 0.75))
                shard.addLine(to: polar(p, spin + 3.9, radius * 0.5))
                shard.closeSubpath()
                ctx.fill(shard, with: .color(Color(hex: 0xBFEFFF).opacity(0.55 * (1 - t))))
                ctx.stroke(shard, with: .color(.white.opacity(1 - t)), lineWidth: 1.2)
            }

        case .food:
            spray(16, from: target, speed: 160...520, gravity: 420, key: 90) { _, p, _, r in
                dot(p, (2.5 + r * 4.5) * (1 - t), [Color(hex: 0xFFB45E), Color(hex: 0xFFE3A8), Color(hex: 0xA4E07A)][Int(r * 2.99)], 1 - t)
            }

        case .plant:
            // 藤蔓從腳下長出來纏住對手
            let color = StatusKind.leech.color
            let fade = 1 - easeIn(span(0.72, 1))
            for i in 0..<4 {
                let grow = easeOut(span(Double(i) * 0.06, 0.45 + Double(i) * 0.06))
                let x = (Double(i) - 1.5) * size * 0.42
                var vine = Path()
                let steps = 18
                var tip = ground
                for k in 0...Int(Double(steps) * grow) {
                    let q = Double(k) / Double(steps)
                    tip = CGPoint(x: target.x + x * (1 - q * 0.4) + sin(q * 8 + Double(i) * 1.7) * 12, y: ground.y - q * size * 1.65)
                    if k == 0 { vine.move(to: tip) } else { vine.addLine(to: tip) }
                    if k % 5 == 3 { leaf(CGPoint(x: tip.x + 6, y: tip.y), size: 7, angle: q * 6 + Double(i), color, 0.9 * fade) }
                }
                var solid = ctx
                solid.blendMode = .normal
                solid.stroke(vine, with: .color(Color(hex: 0x3E8E46).opacity(fade)), style: StrokeStyle(lineWidth: 5.5, lineCap: .round, lineJoin: .round))
                ctx.stroke(vine, with: .color(color.opacity(0.7 * fade)), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                glow(tip, 9, color, fade)
            }

        case .electronic:
            charge()
        }
    }

    // MARK: 輔助

    private func shield() {
        let color = Color(hex: 0xA9D2FF)
        let pop = easeOut(span(0, 0.18)) + sin(span(0, 0.4) * 9) * 0.05 * (1 - span(0, 0.4))
        let fade = 1 - easeIn(span(0.55, 1))
        let radius = Double(unit) * 1.15 * pop
        let dome = hexagon(target, radius, rotation: .pi / 6)
        ctx.fill(dome, with: .radialGradient(Gradient(colors: [color.opacity(0.04 * fade), color.opacity(0.32 * fade)]), center: target, startRadius: 0, endRadius: max(1, radius)))
        ctx.stroke(dome, with: .color(color.opacity(0.4 * fade)), lineWidth: 9)
        ctx.stroke(dome, with: .color(.white.opacity(fade)), lineWidth: 2.4)
        var cells = ctx
        cells.clip(to: dome)
        let cell = Double(unit) * 0.3
        for row in -4...4 {
            for column in -4...4 {
                let p = CGPoint(x: target.x + (Double(column) + (row.isMultiple(of: 2) ? 0 : 0.5)) * cell * 1.75, y: target.y + Double(row) * cell * 1.5)
                // 一道亮光由下往上掃過盾面
                let sweep = max(0, 1 - abs((target.y - p.y) / radius - (t * 3 - 1.2)) * 2)
                cells.stroke(hexagon(p, cell, rotation: .pi / 6), with: .color(color.opacity((0.22 + sweep * 0.75) * fade)), lineWidth: 1.2)
            }
        }
    }

    private func flow(_ color: Color) {
        for i in 0..<count(16) {
            let start = rnd(i) * 0.4
            let p = min(1, max(0, (t - start) / 0.6))
            guard p > 0, p < 1 else { continue }
            let e = easeIn(p)
            var point = arc(e, lift: 30 + (rnd(i + 30) - 0.5) * 130)
            point.x += (rnd(i + 60) - 0.5) * 30 * (1 - e)
            let radius = 3 + rnd(i + 90) * 4
            glow(point, radius * 2.8, color, 0.7)
            dot(point, radius * 0.7, .white, 0.9)
        }
        glow(target, Double(unit) * 1.1, color, 0.45 * easeIn(t) * (1 - span(0.85, 1)))
    }

    private func heal() {
        let color = Theme.success
        glow(target, Double(unit) * 1.4, color, 0.45 * bell(t))
        for i in 0..<2 {
            let p = span(Double(i) * 0.2, 0.7 + Double(i) * 0.2)
            // 光環從腳下升到頭頂
            ring(CGPoint(x: target.x, y: ground.y - Double(unit) * 1.7 * easeOut(p)), Double(unit) * 0.95, 4 * bell(p), color, bell(p), squash: 0.3)
        }
        for i in 0..<count(20) {
            let p = (t * 1.3 - rnd(i) * 0.4)
            guard p > 0, p < 1 else { continue }
            let point = CGPoint(x: target.x + (rnd(i + 30) - 0.5) * Double(unit) * 2 + sin(age * 5 + Double(i)) * 5, y: ground.y - p * Double(unit) * 2.1)
            let arm = 3 + rnd(i + 60) * 4
            line(CGPoint(x: point.x - arm, y: point.y), CGPoint(x: point.x + arm, y: point.y), 2.6, i.isMultiple(of: 3) ? .white : color, bell(p))
            line(CGPoint(x: point.x, y: point.y - arm), CGPoint(x: point.x, y: point.y + arm), 2.6, i.isMultiple(of: 3) ? .white : color, bell(p))
        }
    }

    private func cleanse() {
        let y = ground.y - Double(unit) * 1.9 * easeOut(t)
        ring(CGPoint(x: target.x, y: y), Double(unit) * 1.05, 5 * bell(t), .white, bell(t), squash: 0.26)
        for i in 0..<count(16) {
            let p = polar(CGPoint(x: target.x, y: y), rnd(i) * .pi * 2, Double(unit) * (0.5 + rnd(i + 20) * 0.7))
            burst(p, spikes: 4, inner: 1, outer: 4 + rnd(i + 40) * 7, rotation: 0, Color(hex: 0xE8F6FF), bell(t))
        }
    }

    private func charge() {
        let color = Element.thunder.color
        let frame = Int(age / 0.05)
        glow(target, Double(unit) * (0.6 + 0.8 * t), color, 0.6 * bell(t))
        for i in 0..<count(8) {
            let angle = Double(i) / 8 * .pi * 2 + rnd(frame + i) * 0.5
            bolt(from: polar(target, angle, Double(unit) * (1.6 - 0.8 * t)), to: polar(target, angle + 0.3, Double(unit) * 0.35), jitter: 13, width: 1.5, color, bell(t), key: frame * 41 + i * 25)
        }
        // 電路板走線：直角轉彎的亮線往身體跑
        for i in 0..<8 {
            let dir = i.isMultiple(of: 2) ? 1.0 : -1.0
            let y = target.y + (rnd(i + 200) - 0.5) * Double(unit) * 1.8
            let start = CGPoint(x: target.x + dir * Double(unit) * 1.7, y: y)
            var path = Path()
            path.move(to: start)
            path.addLine(to: CGPoint(x: target.x + dir * Double(unit) * 1.05, y: y))
            path.addLine(to: CGPoint(x: target.x + dir * Double(unit) * 0.8, y: y + (target.y - y) * 0.4))
            path.addLine(to: CGPoint(x: target.x + dir * Double(unit) * 0.3, y: y + (target.y - y) * 0.4))
            let p = span(Double(i) * 0.04, 0.6 + Double(i) * 0.04)
            ctx.stroke(path.trimmedPath(from: max(0, p - 0.4), to: p), with: .color(Color(hex: 0x8CF5FF).opacity(1 - span(0.75, 1))), style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
        }
    }

    private func ready() {
        let p = easeOut(t)
        ring(target, Double(unit) * (0.6 + 0.9 * p), 7 * (1 - p), Theme.gold, 1 - p)
        ring(ground, Double(unit) * 1.2 * p, 3 * (1 - p) + 1, Theme.goldLight, 1 - t, squash: 0.28)
        for i in 0..<count(16) {
            let rise = age * (120 + rnd(i) * 200)
            let point = CGPoint(x: target.x + (rnd(i + 30) - 0.5) * Double(unit) * 1.9, y: ground.y - rise)
            line(point, CGPoint(x: point.x, y: point.y + 14 * (1 - t)), 2.2, i.isMultiple(of: 3) ? .white : Theme.gold, 1 - t)
        }
    }

    private func defeat() {
        for i in 0..<count(14) {
            let angle = rnd(i) * .pi * 2
            var p = polar(CGPoint(x: target.x, y: target.y + Double(unit) * 0.4), angle, Double(unit) * 0.9 * easeOut(t) * (0.4 + rnd(i + 20) * 0.7))
            p.y -= t * 22
            glow(p, Double(unit) * 0.34 * (0.6 + t), Color(hex: 0x6C7499), 0.4 * (1 - t))
        }
        for i in 0..<count(12) {
            let point = CGPoint(x: target.x + (rnd(i + 40) - 0.5) * Double(unit) * 1.4 + sin(age * 4 + Double(i)) * 8, y: ground.y - age * (70 + rnd(i + 60) * 110))
            dot(point, 1.5 + rnd(i + 80) * 2.5, Color(hex: 0xD9E2FF), 0.9 * (1 - t))
        }
    }

    private mutating func statusBurst(_ status: StatusKind) {
        let color = status.color
        let pop = easeOut(span(0, 0.25))
        let fade = 1 - easeIn(span(0.5, 1))
        glow(target, Double(unit) * 1.2 * pop, color, 0.6 * fade)
        ring(target, Double(unit) * 1.25 * easeOut(t), 5 * (1 - t), color, 1 - t)
        var icon = ctx.resolve(Image(systemName: status.symbol))
        icon.shading = .color(color.mix(with: .white, by: 0.35).opacity(fade))
        let side = Double(unit) * 0.75 * (1.5 - 0.5 * pop)
        let ratio = icon.size.width / max(1, icon.size.height)
        let height = side / max(1, ratio)
        let center = CGPoint(x: target.x, y: target.y - Double(unit) * 0.35 - 16 * t)
        ctx.blendMode = .normal
        ctx.draw(icon, in: CGRect(x: center.x - height * ratio / 2, y: center.y - height / 2, width: height * ratio, height: height))
        ctx.blendMode = .plusLighter
        for i in 0..<count(12) {
            let p = polar(target, rnd(i) * .pi * 2, Double(unit) * 1.15 * easeOut(t) * (0.5 + rnd(i + 20) * 0.6))
            dot(p, (2 + rnd(i + 40) * 3) * (1 - t), color, 1 - t)
        }
    }

    private func entry(_ element: Element) {
        let color = element.color
        let p = easeOut(t)
        ring(ground, Double(unit) * 1.5 * p, 6 * (1 - p) + 0.5, color, 1 - t, squash: 0.3)
        let width = Double(unit) * 1.3 * (1 - easeIn(t))
        let rect = CGRect(x: target.x - width / 2, y: target.y - 260, width: width, height: ground.y - target.y + 260)
        ctx.fill(Path(rect), with: .linearGradient(Gradient(colors: [.clear, color.opacity(0.55 * (1 - t)), .clear]), startPoint: CGPoint(x: rect.minX, y: 0), endPoint: CGPoint(x: rect.maxX, y: 0)))
        for i in 0..<count(18) {
            let angle = rnd(i) * .pi * 2
            let point = polar(target, angle, Double(unit) * 1.4 * p * (0.5 + rnd(i + 20) * 0.6))
            burst(point, spikes: 4, inner: 1, outer: 3 + rnd(i + 40) * 7, rotation: 0, i.isMultiple(of: 2) ? .white : color, 1 - t)
        }
    }
}

// MARK: - 異常狀態的常駐特效

/// 掛在物靈身上的小特效：灼傷冒火星、麻痺跳電花、濕透滴水……讓人一眼看出中了什麼。
struct StatusAura: View {
    let fighter: Combatant
    var paused: Bool

    private var isActive: Bool { !fighter.statuses.isEmpty || fighter.charged || fighter.guarding }

    var body: some View {
        if isActive && !fighter.isFainted {
            TimelineView(.animation(minimumInterval: 1 / 24, paused: paused || EffectsMode.shared.isReduced)) { timeline in
                Canvas { context, size in
                    let time = timeline.date.timeIntervalSinceReferenceDate
                    context.blendMode = .plusLighter
                    for status in fighter.statuses { draw(status.kind, &context, size, time) }
                    if fighter.charged { drawSparks(&context, size, time, color: Color(hex: 0x8CF5FF), count: 5) }
                    if fighter.guarding {
                        let rect = CGRect(origin: .zero, size: size).insetBy(dx: size.width * 0.06, dy: size.height * 0.06)
                        context.stroke(Path(ellipseIn: rect), with: .color(Color(hex: 0xA9D2FF).opacity(0.4 + 0.2 * sin(time * 5))), lineWidth: 3)
                    }
                }
            }
            .allowsHitTesting(false)
            .transition(.opacity)
        }
    }

    private func noise(_ index: Int) -> Double {
        let value = sin(Double(index) * 91.3458 + 7.1) * 47453.5453
        return value - value.rounded(.down)
    }

    private func draw(_ status: StatusKind, _ context: inout GraphicsContext, _ size: CGSize, _ time: Double) {
        let color = status.color
        func dot(_ x: Double, _ y: Double, _ r: Double, _ opacity: Double) {
            context.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(color.opacity(opacity)))
        }
        switch status {
        case .burn:
            for i in 0..<14 {
                let p = (time * (0.6 + noise(i) * 0.5) + noise(i + 20)).truncatingRemainder(dividingBy: 1)
                dot(size.width * (0.2 + noise(i + 40) * 0.6) + sin(time * 4 + Double(i)) * 4, size.height * (0.92 - p * 0.75), (1 - p) * 4, (1 - p) * 0.9)
            }
        case .soaked:
            for i in 0..<9 {
                let p = (time * (0.7 + noise(i) * 0.5) + noise(i + 20)).truncatingRemainder(dividingBy: 1)
                dot(size.width * (0.2 + noise(i + 40) * 0.6), size.height * (0.25 + p * p * 0.65), 2.4, 0.85 * (1 - p * 0.5))
            }
        case .paralysis:
            drawSparks(&context, size, time, color: color, count: 4)
        case .fear:
            for i in 0..<6 {
                let p = (time * 0.35 + noise(i)).truncatingRemainder(dividingBy: 1)
                let x = size.width * (0.2 + noise(i + 10) * 0.6), y = size.height * (0.55 - p * 0.45), r = 12 + p * 16
                context.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .radialGradient(
                    Gradient(colors: [color.opacity(0.5 * sin(p * .pi)), color.opacity(0)]), center: CGPoint(x: x, y: y), startRadius: 0, endRadius: r
                ))
            }
        case .bind:
            for i in 0..<3 {
                let rect = CGRect(x: size.width * 0.14, y: size.height * (0.36 + Double(i) * 0.17) + sin(time * 2 + Double(i)) * 2, width: size.width * 0.72, height: 16)
                context.stroke(Path(ellipseIn: rect).trimmedPath(from: 0, to: 0.5), with: .color(color.opacity(0.85)), style: StrokeStyle(lineWidth: 2.6, lineCap: .round))
            }
        case .leech:
            for i in 0..<8 {
                let p = (time * 0.45 + noise(i)).truncatingRemainder(dividingBy: 1)
                let angle = noise(i + 10) * .pi * 2 + p * 2
                dot(size.width / 2 + cos(angle) * size.width * 0.42 * (0.5 + p * 0.5), size.height * 0.55 + sin(angle) * size.height * 0.36 * (0.5 + p * 0.5) - p * 14, 3 * (1 - p), 0.9 * (1 - p))
            }
        }
    }

    private func drawSparks(_ context: inout GraphicsContext, _ size: CGSize, _ time: Double, color: Color, count: Int) {
        let frame = Int(time / 0.09)
        for i in 0..<count {
            guard noise(frame * 13 + i) > 0.45 else { continue }
            let angle = noise(frame * 7 + i * 3) * .pi * 2
            var point = CGPoint(x: size.width / 2 + cos(angle) * size.width * 0.3, y: size.height / 2 + sin(angle) * size.height * 0.3)
            var path = Path()
            path.move(to: point)
            for k in 0..<4 {
                point.x += cos(angle) * 8 + (noise(frame + i * 11 + k) - 0.5) * 18
                point.y += sin(angle) * 8 + (noise(frame + i * 17 + k + 5) - 0.5) * 18
                path.addLine(to: point)
            }
            context.stroke(path, with: .color(color.opacity(0.4)), lineWidth: 5)
            context.stroke(path, with: .color(.white.opacity(0.95)), lineWidth: 1.6)
        }
    }
}
