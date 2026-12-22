import SwiftUI

/// 設定：用自己電腦的顯示卡畫物靈插圖
struct GPUArtSettings: View {
    @AppStorage(GPUPainter.enabledKey) private var isEnabled = false
    @AppStorage(GPUPainter.hostKey) private var host = ""
    @AppStorage(GPUPainter.strengthKey) private var strength = GPUPainter.Strength.balanced.rawValue
    @State private var status = Status.idle
    @State private var draft = ""
    @FocusState private var isEditing: Bool

    private enum Status: Equatable {
        case idle, checking
        case connected(GPUPainter.Server)
        case failed(GPUPainter.Failure)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Toggle(isOn: $isEnabled.animation(.smooth)) {
                HStack(spacing: 12) {
                    Image(systemName: "paintbrush.pointed.fill")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Theme.gold)
                        .frame(width: 30, height: 30)
                        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.gold.opacity(0.15)))
                    Text("用我的顯卡畫插圖").font(AppFont.title(15)).foregroundStyle(Theme.textPrimary)
                }
            }
            .tint(Theme.gold)

            Text("拍到物品後，把去背照片傳到你自己的電腦，畫成同風格的物靈。原本的插圖也會留著，隨時可以在物靈的詳細頁切換。")
                .font(AppFont.ui(13))
                .foregroundStyle(Theme.textSecondary)

            if isEnabled {
                VStack(alignment: .leading, spacing: 8) {
                    Text("電腦的位址").font(AppFont.title(13)).foregroundStyle(Theme.textSecondary)
                    HStack(spacing: 10) {
                        TextField(text: $draft) { Text(verbatim: "192.168.1.20").foregroundStyle(Theme.textTertiary) }
                            .font(.system(size: 16, weight: .semibold, design: .monospaced))
                            .foregroundStyle(Theme.textPrimary)
                            .keyboardType(.numbersAndPunctuation)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .focused($isEditing)
                            .submitLabel(.done)
                            .onSubmit { check() }
                            .padding(.horizontal, 14)
                            .frame(height: 44)
                            .background(Capsule().fill(Color.black.opacity(0.25)))
                            .overlay(Capsule().strokeBorder(isEditing ? Theme.gold : Theme.border, lineWidth: 1))
                            .accessibilityLabel(Text("電腦的位址"))
                        Button("測試連線") { check() }
                            .buttonStyle(PillButtonStyle(filled: true))
                            .disabled(draft.isEmpty || status == .checking)
                            .opacity(draft.isEmpty ? 0.5 : 1)
                    }
                    statusLine
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("畫風").font(AppFont.title(13)).foregroundStyle(Theme.textSecondary)
                    HStack(spacing: 8) {
                        ForEach(GPUPainter.Strength.allCases) { option in
                            let selected = strength == option.rawValue
                            Button {
                                Haptics.selection()
                                withAnimation(.smooth(duration: 0.2)) { strength = option.rawValue }
                            } label: {
                                Text(option.title)
                                    .font(AppFont.title(14))
                                    .foregroundStyle(selected ? Theme.ink : Theme.textPrimary)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.7)
                                    .frame(maxWidth: .infinity, minHeight: 38)
                                    .background(Capsule().fill(selected ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(Color.white.opacity(0.06))))
                            }
                            .buttonStyle(PressableStyle())
                            .accessibilityAddTraits(selected ? .isSelected : [])
                        }
                    }
                }

                Text("電腦要開著 ComfyUI，手機要在同一個 Wi‑Fi（或用 Tailscale）。照片只會傳到這個位址；連不到時會照原本的方式出圖。")
                    .font(AppFont.ui(12))
                    .foregroundStyle(Theme.textTertiary)
            }
        }
        .padding(16)
        .glassCard(cornerRadius: 20)
        .onAppear { draft = host }
        // 改了位址但還沒測試，先收起上一次的結果
        .onChange(of: draft) { if draft != host { status = .idle } }
    }

    @ViewBuilder
    private var statusLine: some View {
        switch status {
        case .idle:
            EmptyView()
        case .checking:
            HStack(spacing: 8) {
                ProgressView().controlSize(.small).tint(Theme.gold)
                Text("連線中……").foregroundStyle(Theme.textSecondary)
            }
            .font(AppFont.ui(13))
        case .connected(let server):
            Label { Text(verbatim: "\(server.gpu) · \(server.model.displayName)") } icon: { Image(systemName: "checkmark.circle.fill") }
                .font(AppFont.title(13))
                .foregroundStyle(Theme.success)
        case .failed(let failure):
            Label { Text(failure.message) } icon: { Image(systemName: "exclamationmark.triangle.fill") }
                .font(AppFont.ui(13))
                .foregroundStyle(Theme.danger)
        }
    }

    private func check() {
        isEditing = false
        guard let base = GPUPainter.baseURL(from: draft) else {
            withAnimation { status = .failed(.badAddress) }
            return
        }
        host = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        draft = host
        withAnimation { status = .checking }
        Task {
            let result: Status
            do throws(GPUPainter.Failure) { result = .connected(try await GPUPainter.connect(base)) } catch { result = .failed(error) }
            // 等的時候又改了位址，就不要顯示舊的結果
            guard status == .checking else { return }
            withAnimation { status = result }
            if case .connected = result { Haptics.success() } else { Haptics.error() }
        }
    }
}
