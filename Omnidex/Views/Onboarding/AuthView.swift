import SwiftUI
import Pow

/// Email 登入／註冊（Firebase Auth）。沒有 GoogleService-Info.plist 時可用離線模式。
struct AuthView: View {
    @Environment(AppModel.self) private var app
    @Namespace private var namespace

    enum Mode: Hashable { case signIn, signUp }
    enum Field: Hashable { case name, email, password }

    @State private var mode: Mode = .signUp
    @State private var name = ""
    @State private var email = ""
    @State private var password = ""
    @State private var isWorking = false
    @State private var errorText: String?
    @State private var infoText: String?
    @State private var shake = 0
    @State private var showOffline = false
    @FocusState private var focus: Field?

    private var canSubmit: Bool {
        email.contains("@") && password.count >= 6 && (mode == .signIn || !name.trimmingCharacters(in: .whitespaces).isEmpty)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                VStack(spacing: 10) {
                    ZStack {
                        MagicCircle(color: Theme.gold, speed: 0.3)
                            .frame(width: 150, height: 150)
                            .opacity(0.7)
                        if let icon = UIImage(named: "app_icon_art") {
                            Image(uiImage: icon).resizable().scaledToFit().frame(width: 92, height: 92)
                                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                        } else {
                            DoctorAvatar(size: 92)
                        }
                    }
                    Text("萬物圖鑑")
                        .font(AppFont.display(36))
                        .foregroundStyle(Theme.textPrimary)
                    Text("登入後物靈會同步到雲端\n還能加好友、送卡、對戰")
                        .font(AppFont.story(15))
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.center)
                }
                .padding(.top, 30)

                if app.cloud.isConfigured {
                    form
                } else {
                    notConfigured
                }

                if app.cloud.isConfigured {
                    Button {
                        withAnimation(.spring(duration: 0.4)) { showOffline.toggle() }
                    } label: {
                        Text(showOffline ? "收起離線模式" : "先用離線模式試玩")
                            .font(AppFont.title(14))
                            .foregroundStyle(Theme.textSecondary)
                            .underline()
                    }
                }
                if showOffline || !app.cloud.isConfigured {
                    offlineCard
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 40)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    // MARK: 表單

    private var form: some View {
        VStack(spacing: 14) {
            HStack(spacing: 0) {
                modeButton(.signUp, title: String(localized: "註冊"))
                modeButton(.signIn, title: String(localized: "登入"))
            }
            .padding(4)
            .background(Capsule().fill(Theme.surface.opacity(0.9)))
            .overlay(Capsule().strokeBorder(Theme.border))

            if mode == .signUp {
                field(icon: "person.fill", placeholder: String(localized: "訓練家名稱"), text: $name, field: .name)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
            field(icon: "envelope.fill", placeholder: "Email", text: $email, field: .email)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
            field(icon: "lock.fill", placeholder: String(localized: "密碼（至少 6 個字元）"), text: $password, field: .password, secure: true)

            if let errorText {
                Label(errorText, systemImage: "exclamationmark.circle.fill")
                    .font(AppFont.ui(13))
                    .foregroundStyle(Theme.danger)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .transition(.opacity)
            }
            if let infoText {
                Label(infoText, systemImage: "checkmark.circle.fill")
                    .font(AppFont.ui(13))
                    .foregroundStyle(Theme.success)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            Button {
                submit()
            } label: {
                if isWorking {
                    ProgressView().tint(Theme.ink)
                } else {
                    Text(mode == .signUp ? "建立帳號" : "登入")
                }
            }
            .buttonStyle(GoldButtonStyle())
            .disabled(!canSubmit || isWorking)
            .changeEffect(.shake(rate: .fast), value: shake)

            if mode == .signIn {
                Button("忘記密碼？") { resetPassword() }
                    .font(AppFont.title(14))
                    .foregroundStyle(Theme.gold)
            }
        }
        .padding(20)
        .glassCard()
        .animation(.spring(duration: 0.35), value: mode)
        .animation(.spring(duration: 0.3), value: errorText)
    }

    private func modeButton(_ value: Mode, title: String) -> some View {
        Button {
            Haptics.selection()
            withAnimation(.spring(duration: 0.35)) {
                mode = value
                errorText = nil
                infoText = nil
            }
        } label: {
            Text(title)
                .font(AppFont.title(15))
                .foregroundStyle(mode == value ? Theme.ink : Theme.textSecondary)
                .frame(maxWidth: .infinity, minHeight: 38)
                .background {
                    if mode == value {
                        Capsule().fill(Theme.goldGradient).matchedGeometryEffect(id: "mode", in: namespace)
                    }
                }
        }
        .buttonStyle(.plain)
    }

    private func field(icon: String, placeholder: String, text: Binding<String>, field: Field, secure: Bool = false) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(focus == field ? Theme.gold : Theme.textTertiary)
                .frame(width: 20)
            Group {
                if secure {
                    SecureField(placeholder, text: text)
                } else {
                    TextField(placeholder, text: text)
                }
            }
            .font(AppFont.ui(16))
            .foregroundStyle(Theme.textPrimary)
            .autocorrectionDisabled()
            .focused($focus, equals: field)
            .submitLabel(field == .password ? .go : .next)
            .onSubmit {
                switch field {
                case .name: focus = .email
                case .email: focus = .password
                case .password: if canSubmit { submit() }
                }
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 52)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.black.opacity(0.25)))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(focus == field ? Theme.gold.opacity(0.7) : Theme.border, lineWidth: 1))
    }

    private var notConfigured: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "exclamationmark.icloud.fill")
                .font(.system(size: 22))
                .foregroundStyle(Theme.gold)
            VStack(alignment: .leading, spacing: 4) {
                Text("還沒設定 Firebase").font(AppFont.title(16)).foregroundStyle(Theme.textPrimary)
                Text("專案裡缺少 GoogleService-Info.plist，暫時無法登入。可以先用離線模式體驗所有單機功能。")
                    .font(AppFont.ui(13))
                    .foregroundStyle(Theme.textSecondary)
            }
        }
        .padding(16)
        .glassCard(cornerRadius: 18)
    }

    private var offlineCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("離線模式").font(AppFont.title(16)).foregroundStyle(Theme.textPrimary)
            Text("資料只存在這台裝置，沒有好友、送卡與好友對戰。之後可以在「我的」改登入。")
                .font(AppFont.ui(13))
                .foregroundStyle(Theme.textSecondary)
            field(icon: "person.fill", placeholder: String(localized: "訓練家名稱"), text: $name, field: .name)
            Button {
                let trimmed = name.trimmingCharacters(in: .whitespaces)
                Haptics.success()
                app.startOffline(name: trimmed.isEmpty ? String(localized: "訓練家") : trimmed)
            } label: {
                Label("離線開始", systemImage: "airplane")
            }
            .buttonStyle(GhostButtonStyle(height: 48, tint: Theme.gold))
        }
        .padding(18)
        .glassCard(cornerRadius: 20)
    }

    // MARK: 動作

    private func submit() {
        guard canSubmit else { return }
        focus = nil
        isWorking = true
        errorText = nil
        infoText = nil
        let trimmedName = name.trimmingCharacters(in: .whitespaces)
        let mail = email.trimmingCharacters(in: .whitespaces)
        Task {
            do {
                if mode == .signUp {
                    try await app.cloud.signUp(email: mail, password: password, name: trimmedName)
                    app.syncSession()
                    app.updateTrainer { $0.name = trimmedName }
                    app.scheduleSync()
                } else {
                    try await app.cloud.signIn(email: mail, password: password)
                    app.syncSession()
                }
                Haptics.success()
            } catch {
                errorText = CloudService.message(for: error)
                shake += 1
                Haptics.error()
            }
            isWorking = false
        }
    }

    private func resetPassword() {
        guard email.contains("@") else {
            errorText = String(localized: "先輸入 Email，再按忘記密碼")
            return
        }
        Task {
            do {
                try await app.cloud.sendPasswordReset(email: email.trimmingCharacters(in: .whitespaces))
                errorText = nil
                infoText = String(localized: "重設密碼信已寄出，請查看信箱")
            } catch {
                errorText = CloudService.message(for: error)
            }
        }
    }
}
