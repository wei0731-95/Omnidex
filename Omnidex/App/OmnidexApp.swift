import SwiftUI
import SwiftData
import TipKit

@main
struct OmnidexApp: App {
    @State private var app = AppModel()

    init() {
        LaunchTimer.mark("app init")
        // 「我的 → 重新顯示提示」會在下次啟動時重設
        if UserDefaults.standard.bool(forKey: "resetTipsOnLaunch") {
            try? Tips.resetDatastore()
            UserDefaults.standard.set(false, forKey: "resetTipsOnLaunch")
        }
        try? Tips.configure([.displayFrequency(.immediate)])
        LaunchTimer.mark("tips configured")
        CloudService.shared.configure()
        LaunchTimer.mark("firebase configured")
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(app)
                .preferredColorScheme(.dark)
        }
    }
}

/// 依階段切換：開場 → 登入 → 主畫面
struct RootView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            // 主畫面的每個分頁自己畫星空（只有看得到的那頁會畫）
            if app.phase != .main {
                StarfieldBackground()
            }

            switch app.phase {
            case .launching:
                LaunchView()
                    .transition(.opacity)
            case .onboarding:
                OnboardingView()
                    .transition(.opacity)
            case .auth:
                AuthView()
                    .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .opacity))
            case .main:
                if let container = app.container {
                    MainView()
                        .modelContainer(container)
                        .id(app.storeKey)
                        .transition(.opacity.combined(with: .scale(scale: 1.04)))
                }
            }
        }
        .animation(.smooth(duration: 0.5), value: app.phase)
        .tint(Theme.gold)
        .tipImageStyle(Theme.gold)
        .onAppear {
            // 提示與成就橫幅放在最上層的視窗，捕捉、對戰畫面打開時也看得到
            OverlayWindow.install(app: app)
            app.syncSession()
            if let context = app.context { GameContent.relocalizeDemoIfNeeded(in: context) }
        }
        .onOpenURL { url in
            // Widget 點擊：omnidex://capture
            if url.host() == "capture", app.phase == .main { app.isCapturePresented = true }
            // 好友連結：omnidex://friend/OMNI-1234 → 填進「我的」頁的好友碼欄位
            if url.host() == "friend", let code = url.pathComponents.last(where: { $0 != "/" }), app.phase == .main {
                app.pendingFriendCode = code.uppercased()
                app.selectedTab = .profile
            }
        }
        .onChange(of: app.cloud.uid) { _, _ in app.syncSession() }
        .onChange(of: app.cloud.authResolved) { _, _ in app.syncSession() }
        .onChange(of: app.offlineMode) { _, _ in app.syncSession() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                app.refreshDailyQuests()
                app.updateWidget()
                app.retryCloudBootstrapIfNeeded()
            }
        }
    }
}

struct LaunchView: View {
    @State private var pulse = false

    var body: some View {
        VStack(spacing: 18) {
            Image("app_icon_art")
                .resizable()
                .scaledToFit()
                .frame(width: 112, height: 112)
                .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                .scaleEffect(pulse ? 1.04 : 0.96)
                .shadow(color: Theme.gold.opacity(0.6), radius: pulse ? 24 : 8)
            Text("萬物圖鑑")
                .font(AppFont.display(30))
                .foregroundStyle(Theme.textPrimary)
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { pulse = true }
        }
    }
}
