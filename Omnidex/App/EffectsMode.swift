import SwiftUI

/// 省電模式：關掉背景粒子、卡片箔光動畫、漂浮與旋轉等一直在跑的特效。
/// 使用者手動開啟，或手機進入低電量模式時自動開啟。
@MainActor
@Observable
final class EffectsMode {
    static let shared = EffectsMode()

    /// 設定裡的開關
    var userEnabled: Bool {
        didSet { UserDefaults.standard.set(userEnabled, forKey: "powerSaving") }
    }
    private(set) var lowPower: Bool

    /// 目前是否要減少特效
    var isReduced: Bool { userEnabled || lowPower }

    private init() {
        userEnabled = UserDefaults.standard.bool(forKey: "powerSaving")
        lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        NotificationCenter.default.addObserver(forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated {
                EffectsMode.shared.lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
            }
        }
    }
}
