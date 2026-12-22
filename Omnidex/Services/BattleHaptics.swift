import CoreHaptics
import UIKit

/// 對戰專用的觸覺：用瞬擊（像被打到）和持續震（像蓄力、餘震）組合。
/// 不支援 Core Haptics 的裝置退回一般的 UIImpact。
@MainActor
final class BattleHaptics {
    static let shared = BattleHaptics()

    enum Pattern {
        /// 普通命中，強度 0…1
        case jab(Double)
        case heavy
        case critical
        /// 必殺：震動一路升高
        case ultimateCharge
        case ultimateImpact
        case guardUp
        case knockout
    }

    private var engine: CHHapticEngine?
    private let isSupported = CHHapticEngine.capabilitiesForHardware().supportsHaptics

    private init() {}

    /// 進對戰畫面時先把引擎開好，第一下才不會慢半拍
    func prepare() {
        guard isSupported, Haptics.isEnabled, engine == nil else { return }
        guard let new = try? CHHapticEngine() else { return }
        new.playsHapticsOnly = true
        new.isAutoShutdownEnabled = true
        // 系統收回引擎（來電、進背景）就丟掉，下次要用再開新的
        new.resetHandler = { Task { @MainActor in BattleHaptics.shared.engine = nil } }
        new.stoppedHandler = { _ in Task { @MainActor in BattleHaptics.shared.engine = nil } }
        try? new.start()
        engine = new
    }

    func play(_ pattern: Pattern) {
        guard Haptics.isEnabled else { return }
        guard isSupported else { return fallback(pattern) }
        prepare()
        guard let engine,
              let haptic = try? CHHapticPattern(events: events(for: pattern), parameterCurves: curves(for: pattern)),
              let player = try? engine.makePlayer(with: haptic) else { return fallback(pattern) }
        do {
            try engine.start()
            try player.start(atTime: CHHapticTimeImmediate)
        } catch {
            fallback(pattern)
        }
    }

    // MARK: 樣式

    private func hit(_ time: Double, _ intensity: Double, _ sharpness: Double) -> CHHapticEvent {
        CHHapticEvent(eventType: .hapticTransient, parameters: [
            CHHapticEventParameter(parameterID: .hapticIntensity, value: Float(intensity)),
            CHHapticEventParameter(parameterID: .hapticSharpness, value: Float(sharpness)),
        ], relativeTime: time)
    }

    private func rumble(_ time: Double, _ duration: Double, _ intensity: Double, _ sharpness: Double) -> CHHapticEvent {
        CHHapticEvent(eventType: .hapticContinuous, parameters: [
            CHHapticEventParameter(parameterID: .hapticIntensity, value: Float(intensity)),
            CHHapticEventParameter(parameterID: .hapticSharpness, value: Float(sharpness)),
        ], relativeTime: time, duration: duration)
    }

    private func events(for pattern: Pattern) -> [CHHapticEvent] {
        switch pattern {
        case .jab(let strength):
            let value = min(1, max(0.35, strength))
            return [hit(0, value, 0.55)]
        case .heavy:
            return [hit(0, 1, 0.45), rumble(0.02, 0.14, 0.55, 0.2)]
        case .critical:
            return [hit(0, 1, 0.95), hit(0.05, 0.75, 0.8), hit(0.1, 1, 0.6), rumble(0.1, 0.16, 0.5, 0.25)]
        case .ultimateCharge:
            return [rumble(0, 0.85, 1, 0.35)]
        case .ultimateImpact:
            return [hit(0, 1, 0.3), hit(0.04, 1, 0.8), rumble(0.04, 0.5, 0.9, 0.12)]
        case .guardUp:
            return [hit(0, 0.9, 1), hit(0.06, 0.5, 1)]
        case .knockout:
            return [hit(0, 1, 0.15), rumble(0, 0.7, 0.8, 0.05)]
        }
    }

    private func curves(for pattern: Pattern) -> [CHHapticParameterCurve] {
        func curve(_ points: [(Double, Double)]) -> [CHHapticParameterCurve] {
            [CHHapticParameterCurve(
                parameterID: .hapticIntensityControl,
                controlPoints: points.map { .init(relativeTime: $0.0, value: Float($0.1)) },
                relativeTime: 0
            )]
        }
        switch pattern {
        case .ultimateCharge: return curve([(0, 0.15), (0.6, 0.6), (0.85, 1)])
        case .ultimateImpact: return curve([(0, 1), (0.2, 0.8), (0.54, 0)])
        case .knockout: return curve([(0, 1), (0.3, 0.6), (0.7, 0)])
        default: return []
        }
    }

    private func fallback(_ pattern: Pattern) {
        switch pattern {
        case .jab(let strength): Haptics.impact(.rigid, intensity: min(1, max(0.4, strength)))
        case .guardUp: Haptics.rigid()
        case .ultimateCharge: Haptics.soft()
        case .heavy, .critical, .ultimateImpact: Haptics.heavy()
        case .knockout: Haptics.warning()
        }
    }
}
