import AVFoundation
import UIKit

/// 程式合成的短音效，不需要外部音檔。可在設定關閉。
@MainActor
final class SoundFX {
    static let shared = SoundFX()

    enum Effect: Hashable, Sendable {
        case tap, shutter, scan, reveal, rareReveal, legendary, flip
        case hit, superHit, heal, faint, victory, defeat, levelUp, send, questDone
        // 對戰：每種元素的出招聲與命中聲
        case cast(Element), impact(Element)
        // 對戰：近身、會心、連擊第幾段、鐵壁、碎裂、蓄能、必殺、擊倒、異常、能量集滿、換人
        case dash, critical, combo(Int), guardUp, shatter, charge, ultimate, knockout, status, energyReady, switchIn

        /// 進對戰畫面前先在背景算好
        static let battleSet: [Effect] = Element.allCases.flatMap { [.cast($0), .impact($0)] }
            + (1...4).map { .combo($0) }
            + [.hit, .superHit, .heal, .faint, .victory, .defeat, .reveal,
               .dash, .critical, .guardUp, .shatter, .charge, .ultimate, .knockout, .status, .energyReady, .switchIn]
    }

    var isEnabled: Bool {
        get { UserDefaults.standard.object(forKey: "soundEnabled") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "soundEnabled") }
    }

    private let engine = AVAudioEngine()
    private var players: [AVAudioPlayerNode] = []
    private var nextPlayer = 0
    private var buffers: [Effect: AVAudioPCMBuffer] = [:]
    private let format: AVAudioFormat
    private var started = false

    private init() {
        format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!
        // 多段攻擊會同時響好幾個聲音，播放器要夠多才不會互相切斷
        for _ in 0..<12 {
            let player = AVAudioPlayerNode()
            engine.attach(player)
            engine.connect(player, to: engine.mainMixerNode, format: format)
            players.append(player)
        }
        engine.mainMixerNode.outputVolume = 0.55
    }

    /// 在背景把音效先算好（沒算好的會在第一次播放時當場算）
    func prepare(_ effects: [Effect]) {
        guard isEnabled else { return }
        let missing = effects.filter { buffers[$0] == nil }
        guard !missing.isEmpty else { return }
        let sampleRate = format.sampleRate
        Task {
            let rendered = await Task.detached(priority: .userInitiated) {
                missing.map { ($0, Self.samples(for: $0, sampleRate: sampleRate)) }
            }.value
            for (effect, samples) in rendered where buffers[effect] == nil {
                buffers[effect] = makeBuffer(samples)
            }
        }
    }

    private func buffer(for effect: Effect) -> AVAudioPCMBuffer? {
        if let ready = buffers[effect] { return ready }
        let new = makeBuffer(Self.samples(for: effect, sampleRate: format.sampleRate))
        buffers[effect] = new
        return new
    }

    private func makeBuffer(_ samples: [Float]) -> AVAudioPCMBuffer? {
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)),
              let channel = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        for index in samples.indices { channel[index] = samples[index] }
        return buffer
    }

    func play(_ effect: Effect, volume: Float = 1) {
        guard isEnabled, let buffer = buffer(for: effect) else { return }
        if !started {
            try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
            try? AVAudioSession.sharedInstance().setActive(true)
            do { try engine.start(); started = true } catch { return }
        }
        let player = players[nextPlayer]
        nextPlayer = (nextPlayer + 1) % players.count
        player.stop()
        player.volume = volume
        player.scheduleBuffer(buffer, at: nil)
        player.play()
    }

    // MARK: 合成

    private struct Note: Sendable {
        var start: Double
        var duration: Double
        /// 雜訊的 frequency 是濾波截止頻率（0 = 不濾波）
        var frequency: Double
        var endFrequency: Double? = nil
        var volume: Double = 0.5
        var wave: Wave = .sine
        var attack: Double = 0.005
        /// 尾音衰減：越小拖越長
        var decay: Double = 2.2
    }

    /// noise：低通雜訊（火、水、風、爆炸）；hiss：高通雜訊（電、碎玻璃、斬擊）
    private enum Wave: Sendable { case sine, triangle, square, noise, hiss }

    nonisolated private static func samples(for effect: Effect, sampleRate: Double) -> [Float] {
        let notes = score(for: effect)
        let length = (notes.map { $0.start + $0.duration }.max() ?? 0.1) + 0.05
        let frames = Int(length * sampleRate)
        var channel = [Float](repeating: 0, count: frames)

        var noiseState: UInt32 = 22_222
        for note in notes {
            let startFrame = Int(note.start * sampleRate)
            let count = Int(note.duration * sampleRate)
            var phase = 0.0
            var filtered = 0.0
            for n in 0..<count where startFrame + n < frames {
                let t = Double(n) / sampleRate
                let progress = Double(n) / Double(count)
                let freq = note.frequency + ((note.endFrequency ?? note.frequency) - note.frequency) * progress
                phase += 2 * .pi * freq / sampleRate
                let sample: Double
                switch note.wave {
                case .sine: sample = sin(phase)
                case .triangle: sample = 2 / .pi * asin(sin(phase))
                case .square: sample = sin(phase) >= 0 ? 0.6 : -0.6
                case .noise, .hiss:
                    noiseState = noiseState &* 1_664_525 &+ 1_013_904_223
                    let white = Double(noiseState) / Double(UInt32.max) * 2 - 1
                    if freq > 0 {
                        let k = 1 - exp(-2 * .pi * freq / sampleRate)
                        filtered += (white - filtered) * k
                        // 低通後音量會變小，補回來
                        sample = note.wave == .noise ? filtered * min(6, 1 / k.squareRoot()) : white - filtered
                    } else {
                        sample = white
                    }
                }
                let attack = min(1, t / note.attack)
                let release = pow(1 - progress, note.decay)
                channel[startFrame + n] += Float(sample * note.volume * attack * release)
            }
        }
        // 軟限幅，避免爆音
        for i in 0..<frames { channel[i] = tanhf(channel[i] * 1.2) * 0.85 }
        return channel
    }

    nonisolated private static func score(for effect: Effect) -> [Note] {
        switch effect {
        case .tap:
            return [Note(start: 0, duration: 0.05, frequency: 1800, endFrequency: 1200, volume: 0.25, wave: .triangle)]
        case .shutter:
            return [
                Note(start: 0, duration: 0.05, frequency: 0, volume: 0.5, wave: .noise),
                Note(start: 0.07, duration: 0.06, frequency: 0, volume: 0.35, wave: .noise),
            ]
        case .scan:
            return [Note(start: 0, duration: 0.6, frequency: 400, endFrequency: 1400, volume: 0.18, wave: .triangle, attack: 0.1)]
        case .flip:
            return [Note(start: 0, duration: 0.18, frequency: 0, volume: 0.25, wave: .noise, attack: 0.05)]
        case .reveal:
            return chord([659, 880, 1319], start: 0, step: 0.06, duration: 0.5, volume: 0.25)
        case .rareReveal:
            return chord([523, 784, 1047, 1568], start: 0, step: 0.07, duration: 0.7, volume: 0.25)
        case .legendary:
            return chord([392, 523, 659, 784, 1047, 1319, 1568, 2093], start: 0, step: 0.08, duration: 1.1, volume: 0.22)
                + [Note(start: 0, duration: 1.4, frequency: 196, volume: 0.25, wave: .triangle, attack: 0.2)]
        case .hit:
            return [
                Note(start: 0, duration: 0.12, frequency: 180, endFrequency: 60, volume: 0.6),
                Note(start: 0, duration: 0.08, frequency: 0, volume: 0.25, wave: .noise),
            ]
        case .superHit:
            return [
                Note(start: 0, duration: 0.2, frequency: 260, endFrequency: 50, volume: 0.7),
                Note(start: 0, duration: 0.14, frequency: 0, volume: 0.35, wave: .noise),
                Note(start: 0.05, duration: 0.25, frequency: 1200, endFrequency: 1800, volume: 0.15, wave: .triangle),
            ]
        case .heal:
            return chord([784, 988, 1175, 1568], start: 0, step: 0.05, duration: 0.4, volume: 0.18)
        case .faint:
            return [Note(start: 0, duration: 0.6, frequency: 520, endFrequency: 120, volume: 0.35, wave: .triangle)]
        case .victory:
            return [
                Note(start: 0.00, duration: 0.16, frequency: 523, volume: 0.3, wave: .square),
                Note(start: 0.16, duration: 0.16, frequency: 659, volume: 0.3, wave: .square),
                Note(start: 0.32, duration: 0.16, frequency: 784, volume: 0.3, wave: .square),
                Note(start: 0.48, duration: 0.6, frequency: 1047, volume: 0.32, wave: .square),
            ] + chord([523, 659, 784], start: 0.48, step: 0, duration: 0.6, volume: 0.12)
        case .defeat:
            return [
                Note(start: 0.0, duration: 0.25, frequency: 392, volume: 0.3, wave: .triangle),
                Note(start: 0.25, duration: 0.25, frequency: 330, volume: 0.3, wave: .triangle),
                Note(start: 0.5, duration: 0.6, frequency: 262, volume: 0.3, wave: .triangle),
            ]
        case .levelUp:
            return chord([523, 659, 784, 1047], start: 0, step: 0.07, duration: 0.3, volume: 0.25)
        case .send:
            return [Note(start: 0, duration: 0.35, frequency: 500, endFrequency: 1600, volume: 0.25, wave: .sine, attack: 0.02)]
        case .questDone:
            return chord([880, 1175], start: 0, step: 0.09, duration: 0.35, volume: 0.25)
        case .cast(let element):
            return castScore(element)
        case .impact(let element):
            return impactScore(element)
        case .dash:
            return [Note(start: 0, duration: 0.16, frequency: 600, endFrequency: 3200, volume: 0.4, wave: .noise, attack: 0.06)]
        case .critical:
            return thump(from: 320, volume: 0.8) + [
                Note(start: 0, duration: 0.1, frequency: 2500, volume: 0.5, wave: .hiss),
                Note(start: 0.02, duration: 0.45, frequency: 1760, volume: 0.16, wave: .triangle),
                Note(start: 0.02, duration: 0.45, frequency: 2637, volume: 0.12, wave: .triangle),
            ]
        case .combo(let step):
            // 一段比一段高，連擊越打越爽
            let pitch = 1 + Double(min(4, max(1, step)) - 1) * 0.16
            return [
                Note(start: 0, duration: 0.09, frequency: 240 * pitch, endFrequency: 90, volume: 0.6),
                Note(start: 0, duration: 0.07, frequency: 3000, volume: 0.4, wave: .hiss),
                Note(start: 0, duration: 0.12, frequency: 880 * pitch, volume: 0.12, wave: .triangle),
            ]
        case .guardUp:
            return [
                Note(start: 0, duration: 0.6, frequency: 1244, volume: 0.22, wave: .triangle, attack: 0.002),
                Note(start: 0, duration: 0.5, frequency: 1873, volume: 0.16, attack: 0.002),
                Note(start: 0, duration: 0.35, frequency: 3121, volume: 0.1, attack: 0.002),
                Note(start: 0, duration: 0.05, frequency: 4000, volume: 0.3, wave: .hiss),
            ]
        case .shatter:
            return [Note(start: 0, duration: 0.3, frequency: 5000, volume: 0.45, wave: .hiss)]
                + (0..<6).map { i in
                    Note(start: 0.02 + Double(i) * 0.028, duration: 0.18, frequency: [2793, 3520, 2349, 4186, 3136, 3951][i], volume: 0.1, attack: 0.001)
                }
        case .charge:
            return [
                Note(start: 0, duration: 0.7, frequency: 90, endFrequency: 760, volume: 0.22, wave: .square, attack: 0.25, decay: 0.6),
                Note(start: 0.1, duration: 0.6, frequency: 3000, volume: 0.12, wave: .hiss, attack: 0.3, decay: 0.8),
            ]
        case .ultimate:
            return [
                Note(start: 0, duration: 0.9, frequency: 110, endFrequency: 880, volume: 0.28, wave: .triangle, attack: 0.3, decay: 0.5),
                Note(start: 0, duration: 0.9, frequency: 200, endFrequency: 5000, volume: 0.3, wave: .noise, attack: 0.5, decay: 0.5),
                Note(start: 0.05, duration: 0.16, frequency: 1500, endFrequency: 5000, volume: 0.35, wave: .noise, attack: 0.05),
            ]
        case .knockout:
            return [
                Note(start: 0, duration: 0.9, frequency: 120, endFrequency: 28, volume: 0.95),
                Note(start: 0, duration: 0.7, frequency: 900, endFrequency: 120, volume: 0.5, wave: .noise),
                Note(start: 0, duration: 0.08, frequency: 2500, volume: 0.5, wave: .hiss),
            ]
        case .status:
            return [
                Note(start: 0, duration: 0.3, frequency: 620, endFrequency: 280, volume: 0.2, wave: .triangle),
                Note(start: 0.08, duration: 0.3, frequency: 587, endFrequency: 262, volume: 0.16, wave: .square),
            ]
        case .energyReady:
            return chord([784, 1175, 1568], start: 0, step: 0.045, duration: 0.4, volume: 0.16)
        case .switchIn:
            return [
                Note(start: 0, duration: 0.25, frequency: 400, endFrequency: 2600, volume: 0.3, wave: .noise, attack: 0.08),
                Note(start: 0.12, duration: 0.3, frequency: 523, endFrequency: 1047, volume: 0.2, wave: .triangle),
            ]
        }
    }

    /// 低頻的「咚」：所有重擊的底
    nonisolated private static func thump(from frequency: Double, volume: Double) -> [Note] {
        [Note(start: 0, duration: 0.24, frequency: frequency, endFrequency: 42, volume: volume, attack: 0.002)]
    }

    nonisolated private static func castScore(_ element: Element) -> [Note] {
        switch element {
        case .fire:
            return [Note(start: 0, duration: 0.42, frequency: 300, endFrequency: 1400, volume: 0.45, wave: .noise, attack: 0.12, decay: 1.2)]
        case .water:
            return [
                Note(start: 0, duration: 0.42, frequency: 700, endFrequency: 1700, volume: 0.35, wave: .noise, attack: 0.1, decay: 1.2),
                Note(start: 0.02, duration: 0.2, frequency: 320, endFrequency: 760, volume: 0.18),
                Note(start: 0.14, duration: 0.2, frequency: 420, endFrequency: 980, volume: 0.15),
            ]
        case .thunder:
            return [
                Note(start: 0, duration: 0.3, frequency: 58, endFrequency: 116, volume: 0.25, wave: .square, attack: 0.08, decay: 0.8),
                Note(start: 0, duration: 0.3, frequency: 4200, volume: 0.16, wave: .hiss, attack: 0.1, decay: 0.8),
            ]
        case .wind:
            return [
                Note(start: 0, duration: 0.22, frequency: 700, endFrequency: 4200, volume: 0.4, wave: .noise, attack: 0.09, decay: 1.4),
                Note(start: 0.1, duration: 0.24, frequency: 900, endFrequency: 5200, volume: 0.35, wave: .noise, attack: 0.09, decay: 1.4),
            ]
        case .light:
            return chord([1047, 1319, 1568, 2093], start: 0, step: 0.05, duration: 0.4, volume: 0.13)
        case .dark:
            return [
                Note(start: 0, duration: 0.5, frequency: 98, endFrequency: 65, volume: 0.35, wave: .triangle, attack: 0.18, decay: 0.8),
                Note(start: 0, duration: 0.5, frequency: 104, endFrequency: 69, volume: 0.3, wave: .triangle, attack: 0.18, decay: 0.8),
                Note(start: 0, duration: 0.45, frequency: 200, endFrequency: 700, volume: 0.2, wave: .noise, attack: 0.3, decay: 0.6),
            ]
        }
    }

    nonisolated private static func impactScore(_ element: Element) -> [Note] {
        switch element {
        case .fire:
            return thump(from: 200, volume: 0.75) + [
                Note(start: 0, duration: 0.55, frequency: 2600, endFrequency: 180, volume: 0.6, wave: .noise),
                Note(start: 0.1, duration: 0.3, frequency: 3500, volume: 0.1, wave: .hiss, decay: 1.2),
            ]
        case .water:
            return thump(from: 170, volume: 0.6) + [
                Note(start: 0, duration: 0.5, frequency: 3200, endFrequency: 500, volume: 0.5, wave: .noise),
                Note(start: 0.12, duration: 0.14, frequency: 900, endFrequency: 1500, volume: 0.12),
                Note(start: 0.2, duration: 0.12, frequency: 1200, endFrequency: 1900, volume: 0.1),
            ]
        case .thunder:
            return thump(from: 260, volume: 0.8) + [
                Note(start: 0, duration: 0.12, frequency: 1500, volume: 0.75, wave: .hiss, attack: 0.001),
                Note(start: 0.03, duration: 0.3, frequency: 1800, endFrequency: 70, volume: 0.28, wave: .square),
                Note(start: 0.08, duration: 0.7, frequency: 320, endFrequency: 80, volume: 0.45, wave: .noise),
            ]
        case .wind:
            return thump(from: 220, volume: 0.5) + [
                Note(start: 0, duration: 0.12, frequency: 3500, volume: 0.5, wave: .hiss),
                Note(start: 0.06, duration: 0.12, frequency: 4200, volume: 0.42, wave: .hiss),
                Note(start: 0.12, duration: 0.14, frequency: 5000, volume: 0.36, wave: .hiss),
            ]
        case .light:
            return thump(from: 240, volume: 0.55)
                + chord([1568, 2093, 2637, 3136], start: 0, step: 0.02, duration: 0.7, volume: 0.13)
        case .dark:
            return [
                Note(start: 0, duration: 0.5, frequency: 150, endFrequency: 32, volume: 0.9),
                Note(start: 0, duration: 0.5, frequency: 158, endFrequency: 36, volume: 0.4, wave: .triangle),
                Note(start: 0, duration: 0.45, frequency: 800, endFrequency: 90, volume: 0.45, wave: .noise),
            ]
        }
    }

    nonisolated private static func chord(_ frequencies: [Double], start: Double, step: Double, duration: Double, volume: Double) -> [Note] {
        frequencies.enumerated().map { index, frequency in
            Note(start: start + Double(index) * step, duration: duration, frequency: frequency, volume: volume, wave: .sine, attack: 0.01)
        }
    }
}

/// 觸覺回饋，可在設定關閉
@MainActor
enum Haptics {
    static var isEnabled: Bool {
        get { UserDefaults.standard.object(forKey: "hapticsEnabled") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "hapticsEnabled") }
    }

    static func tap() { impact(.light) }
    static func soft() { impact(.soft) }
    static func heavy() { impact(.heavy) }
    static func rigid() { impact(.rigid) }

    static func impact(_ style: UIImpactFeedbackGenerator.FeedbackStyle, intensity: CGFloat = 1) {
        guard isEnabled else { return }
        UIImpactFeedbackGenerator(style: style).impactOccurred(intensity: intensity)
    }

    static func success() { notify(.success) }
    static func warning() { notify(.warning) }
    static func error() { notify(.error) }

    static func notify(_ type: UINotificationFeedbackGenerator.FeedbackType) {
        guard isEnabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(type)
    }

    static func selection() {
        guard isEnabled else { return }
        UISelectionFeedbackGenerator().selectionChanged()
    }

    /// 傳說出場：連續三下重擊
    static func legendary() {
        guard isEnabled else { return }
        Task { @MainActor in
            for intensity in [0.6, 0.8, 1.0] {
                UIImpactFeedbackGenerator(style: .heavy).impactOccurred(intensity: intensity)
                try? await Task.sleep(for: .milliseconds(120))
            }
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
    }
}
