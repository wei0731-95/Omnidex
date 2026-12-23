import SwiftUI
import SwiftData
import Pow

/// 主畫面：4 個分頁 + 中間凸起的捕捉鈕（自訂分頁列）
struct MainView: View {
    @Environment(AppModel.self) private var app
    @State private var isKeyboardUp = false
    /// 切換分頁時內容滑進來的方向（往右邊的分頁走是 1）
    @State private var slide: CGFloat = 1

    var body: some View {
        @Bindable var app = app
        ZStack(alignment: .bottom) {
            // 系統 TabView 保留各分頁的狀態（捲動位置、導覽），但只繪製目前這一頁，
            // 看不到的分頁不會在背景跑動畫。系統分頁列隱藏，改用下方自訂的分頁列。
            TabView(selection: $app.selectedTab) {
                tab(.dex) { DexView() }
                tab(.doctor) { DoctorView() }
                tab(.battle) { BattleHubView() }
                tab(.profile) { ProfileView() }
            }

            CustomTabBar(selection: $app.selectedTab) {
                Haptics.impact(.medium)
                SoundFX.shared.play(.tap)
                app.isCapturePresented = true
            }
            // 打字時分頁列會被鍵盤頂上來，蓋住輸入框，先收起來
            .offset(y: app.isTabBarHidden || isKeyboardUp ? 140 : 0)
            .opacity(app.isTabBarHidden || isKeyboardUp ? 0 : 1)
            .animation(.spring(duration: 0.35), value: app.isTabBarHidden)
            .animation(.easeOut(duration: 0.2), value: isKeyboardUp)
            .ignoresSafeArea(.keyboard)
        }
        .onChange(of: app.selectedTab) { old, new in slide = new.order > old.order ? 1 : -1 }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in isKeyboardUp = true }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in isKeyboardUp = false }
        .fullScreenCover(isPresented: $app.isCapturePresented) {
            CaptureFlowView()
        }
        .sheet(isPresented: $app.isCheckInPresented) {
            CheckInSheet()
                .presentationDetents([.height(650)])
                .themedSheetBackground()
        }
        .task {
            // 每天第一次打開 App 自動跳出簽到（同一天只跳一次）
            let key = Progression.dateKey(.now)
            guard app.checkInStatus.canClaim, UserDefaults.standard.string(forKey: "checkInAutoShown") != key else { return }
            try? await Task.sleep(for: .seconds(0.9))
            guard !app.isCapturePresented else { return }
            UserDefaults.standard.set(key, forKey: "checkInAutoShown")
            app.isCheckInPresented = true
        }
    }

    @ViewBuilder
    private func tab<Content: View>(_ tab: AppTab, @ViewBuilder content: () -> Content) -> some View {
        content()
            // 每個分頁固定為螢幕寬，任何一頁的內容都不能把整個畫面撐寬
            .containerRelativeFrame(.horizontal)
            .tabBarSafeArea()
            .modifier(TabArrival(isSelected: app.selectedTab == tab, direction: slide))
            .background { StarfieldBackground() }
            .toolbar(.hidden, for: .tabBar)
            .tag(tab)
    }
}

struct CustomTabBar: View {
    @Environment(AppModel.self) private var app
    @Binding var selection: AppTab
    var onCapture: () -> Void
    @Namespace private var namespace
    @State private var glow = false

    private let items: [(AppTab, LocalizedStringKey, String)] = [
        (.dex, "圖鑑", "book.closed"),
        (.doctor, "博士", "bubble.left"),
        (.battle, "對戰", "bolt"),
        (.profile, "我的", "person"),
    ]

    var body: some View {
        ZStack(alignment: .top) {
            // 底板：上緣是弧線，中間往上隆起包住捕捉鈕
            TabBarShape()
                .fill(.ultraThinMaterial)
                .overlay(TabBarShape().fill(LinearGradient(colors: [Theme.surface.opacity(0.86), Theme.bgTop.opacity(0.97)], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.7))))
                .overlay(TabBarShape().stroke(LinearGradient(
                    colors: [Theme.gold.opacity(0.1), Theme.gold.opacity(0.5), Theme.goldLight, Theme.gold.opacity(0.5), Theme.gold.opacity(0.1)],
                    startPoint: .leading, endPoint: .trailing
                ), lineWidth: 1.2))
                .shadow(color: .black.opacity(0.45), radius: 16, y: -4)
                .frame(height: 96)
                .ignoresSafeArea(edges: .bottom)
                .offset(y: -2)

            HStack(spacing: 0) {
                tabButton(items[0])
                tabButton(items[1])
                captureButton
                tabButton(items[2])
                tabButton(items[3])
            }
            .padding(.horizontal, 8)
            .offset(y: 10)
        }
        .frame(height: 70)
    }

    private func tabButton(_ item: (AppTab, LocalizedStringKey, String)) -> some View {
        let isOn = selection == item.0
        return Button {
            guard selection != item.0 else { return }
            Haptics.selection()
            withAnimation(.spring(duration: 0.4, bounce: 0.3)) { selection = item.0 }
        } label: {
            VStack(spacing: 4) {
                ZStack {
                    if isOn {
                        Capsule()
                            .fill(Theme.gold.opacity(0.16))
                            .frame(width: 52, height: 30)
                            .overlay(alignment: .top) {
                                // 選中的分頁上緣亮一小段，像燈打下來
                                Capsule()
                                    .fill(Theme.goldLight)
                                    .frame(width: 22, height: 3)
                                    .shadow(color: Theme.gold, radius: 6, y: 2)
                                    .offset(y: -8)
                            }
                            .matchedGeometryEffect(id: "tab-pill", in: namespace)
                    }
                    Image(systemName: isOn ? item.2 + ".fill" : item.2)
                        .font(.system(size: 20, weight: isOn ? .bold : .regular))
                        .foregroundStyle(isOn ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(Theme.textSecondary))
                        .contentTransition(.symbolEffect(.replace.downUp))
                        .symbolEffect(.bounce, value: isOn)
                        .offset(y: isOn ? -1 : 0)
                }
                .frame(height: 30)
                Text(item.1)
                    .font(AppFont.title(11))
                    .foregroundStyle(isOn ? Theme.gold : Theme.textSecondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 15)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle(scale: 0.9))
    }

    private var captureButton: some View {
        Button(action: onCapture) {
            VStack(spacing: 3) {
                ZStack {
                    Circle()
                        .fill(Theme.bgTop)
                        .frame(width: 80, height: 80)
                    Circle()
                        .fill(RadialGradient(colors: [Theme.gold.opacity(0.55), .clear], center: .center, startRadius: 20, endRadius: 52))
                        .frame(width: 104, height: 104)
                        .opacity(glow ? 1 : 0.4)
                        .blur(radius: 4)
                    Circle()
                        .fill(Theme.goldGradient)
                        .frame(width: 66, height: 66)
                        .overlay(Circle().strokeBorder(Theme.goldLight, lineWidth: 1.5))
                        .overlay(alignment: .top) {
                            Circle()
                                .fill(LinearGradient(colors: [.white.opacity(0.6), .clear], startPoint: .top, endPoint: .center))
                                .frame(width: 58, height: 58)
                                .padding(.top, 3)
                        }
                        .shadow(color: Theme.gold.opacity(0.55), radius: 14, y: 4)
                    Image(systemName: "camera.fill")
                        .font(.system(size: 26, weight: .bold))
                        .foregroundStyle(Theme.ink)
                    if !app.backgroundCaptures.isEmpty {
                        BackgroundCaptureRing(count: app.backgroundCaptures.count)
                    }
                }
                .frame(height: 66)
                Text("捕捉")
                    .font(AppFont.title(11))
                    .foregroundStyle(Theme.textSecondary)
            }
            .offset(y: -25)
            .frame(width: 84)
        }
        .buttonStyle(PressableStyle(scale: 0.9))
        .accessibilityLabel(Text("捕捉"))
        .onAppear { updateGlow() }
        .onChange(of: EffectsMode.shared.isReduced) { _, _ in updateGlow() }
    }

    /// 捕捉鈕的呼吸光暈；省電模式時停住
    private func updateGlow() {
        if EffectsMode.shared.isReduced {
            withAnimation(.easeOut(duration: 0.2)) { glow = true }
        } else {
            glow = false
            withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) { glow = true }
        }
    }
}

/// 分頁列底板：兩側圓角，中間隆起一個弧，剛好包住凸出的捕捉鈕
private struct TabBarShape: Shape {
    func path(in rect: CGRect) -> Path {
        let shoulder: CGFloat = 10   // 兩側比隆起處低多少
        let top = rect.minY + shoulder
        let radius: CGFloat = 26
        let halfWidth: CGFloat = 62
        let rise: CGFloat = 30
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY + 60))
        path.addLine(to: CGPoint(x: rect.minX, y: top + radius))
        path.addQuadCurve(to: CGPoint(x: rect.minX + radius, y: top), control: CGPoint(x: rect.minX, y: top))
        path.addLine(to: CGPoint(x: rect.midX - halfWidth, y: top))
        path.addCurve(
            to: CGPoint(x: rect.midX, y: top - rise),
            control1: CGPoint(x: rect.midX - halfWidth * 0.62, y: top),
            control2: CGPoint(x: rect.midX - halfWidth * 0.6, y: top - rise)
        )
        path.addCurve(
            to: CGPoint(x: rect.midX + halfWidth, y: top),
            control1: CGPoint(x: rect.midX + halfWidth * 0.6, y: top - rise),
            control2: CGPoint(x: rect.midX + halfWidth * 0.62, y: top)
        )
        path.addLine(to: CGPoint(x: rect.maxX - radius, y: top))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: top + radius), control: CGPoint(x: rect.maxX, y: top))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY + 60))
        path.closeSubpath()
        return path
    }
}

/// 背景鑑定中：捕捉鈕外圈轉動，右上角顯示還在跑幾隻
private struct BackgroundCaptureRing: View {
    let count: Int
    @State private var spin = false

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Circle()
                .trim(from: 0, to: 0.28)
                .stroke(Theme.goldLight, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .frame(width: 76, height: 76)
                .rotationEffect(.degrees(spin ? 360 : 0))
            Text(verbatim: "\(count)")
                .font(.system(size: 12, weight: .heavy, design: .rounded))
                .foregroundStyle(Theme.ink)
                .frame(minWidth: 20, minHeight: 20)
                .background(Circle().fill(Theme.goldLight))
                .overlay(Circle().strokeBorder(Theme.bgTop, lineWidth: 2))
                .offset(x: 4, y: -2)
        }
        .frame(width: 76, height: 76)
        .allowsHitTesting(false)
        .accessibilityLabel(Text("背景鑑定中"))
        .onAppear {
            withAnimation(.linear(duration: 1.1).repeatForever(autoreverses: false)) { spin = true }
        }
    }
}

/// 底部留出自訂分頁列的高度。NavigationStack 推進去的頁面不會繼承外層的 inset，要各自加。
struct TabBarSafeArea: ViewModifier {
    @Environment(AppModel.self) private var app

    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .bottom, spacing: 0) {
            Color.clear.frame(height: app.isTabBarHidden ? 0 : 64)
        }
    }
}

extension View {
    func tabBarSafeArea() -> some View { modifier(TabBarSafeArea()) }
}
