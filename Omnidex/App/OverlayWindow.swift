import SwiftUI
import UIKit

/// 疊在所有畫面（包括全螢幕的捕捉、對戰）之上的透明視窗，用來顯示提示與成就橫幅。
/// 不接收觸控，底下的畫面照常操作。
@MainActor
enum OverlayWindow {
    private static var window: UIWindow?

    static func install(app: AppModel) {
        guard window == nil,
              let scene = UIApplication.shared.connectedScenes
                .compactMap({ $0 as? UIWindowScene })
                .first(where: { $0.activationState != .unattached }) else { return }
        let host = UIHostingController(rootView: OverlayLayer().environment(app))
        host.view.backgroundColor = .clear
        let overlay = UIWindow(windowScene: scene)
        overlay.windowLevel = .alert + 1
        overlay.backgroundColor = .clear
        overlay.isUserInteractionEnabled = false
        overlay.rootViewController = host
        overlay.isHidden = false
        window = overlay
    }
}

/// 提示 + 成就解鎖橫幅（一次一則，依序顯示）
private struct OverlayLayer: View {
    @Environment(AppModel.self) private var app
    @State private var banner: BannerItem?

    private struct BannerItem: Identifiable {
        let id = UUID()
        let batch: [Achievement]
    }

    var body: some View {
        VStack(spacing: 8) {
            if let toast = app.toast {
                ToastView(toast: toast)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
            if let banner {
                AchievementBanner(batch: banner.batch)
                    .id(banner.id)
                    .transition(.move(edge: .top).combined(with: .opacity).combined(with: .scale(scale: 0.9)))
            }
            Spacer(minLength: 0)
        }
        .padding(.top, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .tint(Theme.gold)
        .preferredColorScheme(.dark)
        .onChange(of: app.achievementBanners.count, initial: true) { _, _ in showNext() }
        .onChange(of: app.phase) { _, _ in showNext() }
    }

    private func showNext() {
        guard banner == nil, app.phase == .main, let next = app.achievementBanners.first else { return }
        app.achievementBanners.removeFirst()
        SoundFX.shared.play(.rareReveal)
        Haptics.success()
        let item = BannerItem(batch: next)
        withAnimation(.spring(duration: 0.55, bounce: 0.35)) { banner = item }
        Task {
            try? await Task.sleep(for: .seconds(3.4))
            withAnimation(.easeOut(duration: 0.35)) { banner = nil }
            try? await Task.sleep(for: .seconds(0.45))
            showNext()
        }
    }
}
