import SwiftUI
import SwiftData
import TipKit
import Pow

/// 萬物博士：今日任務＋問博士（Foundation Models，會用 Tool 查你的圖鑑）
struct DoctorView: View {
    @Environment(AppModel.self) private var app
    @Query(sort: \Quest.slot) private var allQuests: [Quest]
    @Query private var monsters: [Monster]
    @State private var input = ""
    @FocusState private var isFocused: Bool
    @State private var poke = 0
    private let askTip = AskDoctorTip()

    private var quests: [Quest] {
        let key = Progression.dateKey(.now)
        return allQuests.filter { $0.dateKey == key }
    }

    private let quickQuestions: [LocalizedStringResource] = [
        "我還缺哪些屬性？",
        "我最強的物靈是誰？",
        "今天的任務怎麼解？",
        "哪隻可以進化？",
    ]

    var body: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    hero
                        .entrance(0)
                    questSection
                    chatSection
                        .entrance(5)
                    Color.clear.frame(height: 1).id("bottom")
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 16)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: app.chat.messages.last?.text) {
                // 串流時每個字都會觸發，動畫捲動會互相打架造成卡頓；串流中直接捲到底
                if app.chat.isResponding {
                    reader.scrollTo("bottom", anchor: .bottom)
                } else {
                    withAnimation(.easeOut(duration: 0.25)) { reader.scrollTo("bottom", anchor: .bottom) }
                }
            }
            // 先載入對話模型，第一個問題就不用等模型開機
            .task { app.chat.prewarm() }
            .onChange(of: isFocused) { _, focused in
                app.isTabBarHidden = focused
                if focused {
                    Task {
                        try? await Task.sleep(for: .seconds(0.35))
                        withAnimation { reader.scrollTo("bottom", anchor: .bottom) }
                    }
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { inputBar }
        }
    }

    // MARK: 頂部

    private var hero: some View {
        ZStack(alignment: .bottomTrailing) {
            VStack(alignment: .leading, spacing: 10) {
                Text(verbatim: "PROFESSOR")
                    .font(.system(size: 13, weight: .heavy, design: .rounded))
                    .tracking(4)
                    .foregroundStyle(Theme.goldGradient)
                Text("萬物博士")
                    .font(AppFont.display(32))
                    .foregroundStyle(Theme.textPrimary)
                Text(greeting)
                    .font(AppFont.story(15))
                    .foregroundStyle(Theme.textSecondary)
                    .frame(maxWidth: 200, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 6) {
                    Circle()
                        .fill(app.chat.isAIAvailable ? Theme.success : Theme.gold)
                        .frame(width: 7, height: 7)
                        .shadow(color: app.chat.isAIAvailable ? Theme.success : Theme.gold, radius: 4)
                    Text(app.chat.isAIAvailable ? "Apple Intelligence 連線中" : "用內建知識回答")
                        .font(AppFont.ui(12))
                        .foregroundStyle(Theme.textSecondary)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Capsule().fill(Color.black.opacity(0.25)))
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)

            Group {
                if let portrait = UIImage(named: "doctor_portrait") {
                    // 博士會呼吸，點他會跳一下
                    LivingArt(trigger: poke, reaction: .wiggle) {
                        Image(uiImage: portrait)
                            .resizable()
                            .scaledToFit()
                    }
                    .frame(height: 190)
                    .shadow(color: .black.opacity(0.4), radius: 10, y: 6)
                } else {
                    DoctorAvatar(size: 112)
                        .padding(22)
                }
            }
            .onTapGesture {
                poke += 1
                Haptics.soft()
                SoundFX.shared.play(.tap)
            }
            .accessibilityHidden(true)
        }
        .frame(minHeight: 190)
        .background {
            ZStack {
                LinearGradient(colors: [Color(hex: 0x2A1F6E), Color(hex: 0x141A48)], startPoint: .topLeading, endPoint: .bottomTrailing)
                Circle()
                    .fill(RadialGradient(colors: [Theme.gold.opacity(0.35), .clear], center: .center, startRadius: 0, endRadius: 120))
                    .frame(width: 240, height: 240)
                    .offset(x: 110, y: 20)
                MagicCircle(color: Theme.gold.opacity(0.5), speed: 0.2)
                    .frame(width: 260, height: 260)
                    .offset(x: 120, y: 30)
                    .opacity(0.35)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(LinearGradient(colors: [Theme.gold.opacity(0.6), Theme.border.opacity(0.4)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1))
        .cardShadow(cornerRadius: 26, color: .black.opacity(0.35), radius: 14, y: 8)
    }

    private var greeting: String {
        let name = app.trainer.name.isEmpty ? String(localized: "訓練家") : app.trainer.name
        let hour = Calendar.current.component(.hour, from: .now)
        switch hour {
        case 5..<11: return String(localized: "早安，\(name)！今天也來發現新的物靈吧。")
        case 11..<17: return String(localized: "午安，\(name)！身邊的東西都在等你喚醒喔。")
        case 17..<22: return String(localized: "晚上好，\(name)！夜晚的物靈特別有個性。")
        default: return String(localized: "這麼晚還沒睡，\(name)？深夜是捕捉稀有物靈的好時機！")
        }
    }

    // MARK: 任務

    private var questSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: String(localized: "今日任務")) {
                let streak = app.captureStreak()
                if streak > 0 {
                    Label("連續捕捉 \(streak) 天", systemImage: "flame.fill")
                        .font(AppFont.title(13))
                        .foregroundStyle(Element.fire.color)
                }
            }
            if quests.isEmpty {
                Text("任務準備中……")
                    .font(AppFont.ui(14))
                    .foregroundStyle(Theme.textSecondary)
                    .onAppear { app.refreshDailyQuests() }
            }
            ForEach(Array(quests.enumerated()), id: \.element.persistentModelID) { index, quest in
                QuestCard(quest: quest) { app.claim(quest) }
                    .entrance(index + 1)
            }
            if !quests.isEmpty {
                QuestChestCard(claimed: quests.filter(\.isClaimed).count, total: quests.count)
                    .entrance(4)
            }
        }
    }

    // MARK: 對話

    private var chatSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: String(localized: "問問博士"))

            TipView(askTip)
                .tipBackground(Theme.surface.opacity(0.9))
                .tipImageStyle(Theme.gold)
                .tint(Theme.gold)

            if app.chat.messages.isEmpty {
                DoctorBubble(
                    text: monsters.isEmpty
                        ? String(localized: "有什麼想問的嗎？先去捕捉幾隻物靈，我就能幫你分析圖鑑囉！")
                        : String(localized: "有什麼想問的嗎？我可以幫你翻翻圖鑑裡的 \(monsters.count) 隻物靈。"),
                    typewriter: false
                )
            }

            ForEach(app.chat.messages) { message in
                ChatRow(message: message)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Array(quickQuestions.enumerated()), id: \.offset) { _, question in
                        Button {
                            send(String(localized: question))
                        } label: {
                            Text(question)
                                .font(AppFont.title(14))
                                .foregroundStyle(Theme.goldLight)
                                .padding(.horizontal, 14)
                                .frame(height: 36)
                                .background(Capsule().fill(Theme.gold.opacity(0.1)))
                                .overlay(Capsule().strokeBorder(Theme.gold.opacity(0.45), lineWidth: 1))
                        }
                        .buttonStyle(PressableStyle())
                        .disabled(app.chat.isResponding)
                    }
                }
            }
            .scrollClipDisabled()
        }
        .animation(.spring(duration: 0.35), value: app.chat.messages.count)
    }

    private var inputBar: some View {
        HStack(spacing: 10) {
            TextField("問博士任何問題…", text: $input, axis: .vertical)
                .font(AppFont.ui(16))
                .lineLimit(1...4)
                .focused($isFocused)
                .submitLabel(.send)
                .onSubmit { send(input) }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(Capsule().fill(Theme.surface))
                .overlay(Capsule().strokeBorder(isFocused ? Theme.gold.opacity(0.6) : Theme.border, lineWidth: 1))
            Button {
                send(input)
            } label: {
                Image(systemName: app.chat.isResponding ? "ellipsis" : "arrow.up")
                    .font(.system(size: 18, weight: .heavy))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 46, height: 46)
                    .background(Circle().fill(Theme.goldGradient))
                    .shadow(color: Theme.gold.opacity(0.5), radius: 8)
                    .symbolEffect(.pulse, isActive: app.chat.isResponding)
            }
            .buttonStyle(PressableStyle(scale: 0.88))
            .disabled(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || app.chat.isResponding)
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        // 分頁列顯示時，讓輸入列高過中間凸起的捕捉鈕
        .padding(.bottom, app.isTabBarHidden ? 8 : 50)
        .animation(.spring(duration: 0.3), value: app.isTabBarHidden)
        .background {
            LinearGradient(stops: [
                .init(color: Theme.bgBottom.opacity(0), location: 0),
                // 很快就變成不透明，後面捲過的文字才不會透出來
                .init(color: Theme.bgBottom, location: 0.1),
                .init(color: Theme.bgBottom, location: 1)
            ], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
        }
    }

    private func send(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !app.chat.isResponding else { return }
        input = ""
        askTip.invalidate(reason: .actionPerformed)
        Haptics.tap()
        SoundFX.shared.play(.tap)
        let digest = app.digest()
        Task { await app.chat.send(trimmed, digest: digest) }
    }
}

// MARK: - 任務卡

struct QuestCard: View {
    let quest: Quest
    var onClaim: () -> Void
    @State private var claimTick = 0

    var body: some View {
        let spec = quest.spec
        let fraction = Double(quest.progress) / Double(max(1, quest.target))
        let tint = spec.element?.color ?? Theme.gold
        HStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(tint.opacity(0.16))
                Image(systemName: quest.isCompleted ? "checkmark" : spec.symbol)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(quest.isCompleted ? Theme.success : tint)
            }
            .frame(width: 50, height: 50)

            VStack(alignment: .leading, spacing: 5) {
                // 差一點點放不下時先縮小，避免最後一個字自己掉到第二行
                ViewThatFits(in: .horizontal) {
                    Text(spec.title).font(AppFont.title(16)).lineLimit(1)
                    Text(spec.title).font(AppFont.title(14.5)).lineLimit(1)
                    Text(spec.title).font(AppFont.title(16)).fixedSize(horizontal: false, vertical: true)
                }
                .foregroundStyle(quest.isClaimed ? Theme.textSecondary : Theme.textPrimary)
                .strikethrough(quest.isClaimed, color: Theme.textTertiary)
                HStack(spacing: 8) {
                    GrowingProgress(value: fraction, delay: 0.3) { shown in
                        Capsule().fill(Color.white.opacity(0.1))
                            .overlay(alignment: .leading) {
                                GeometryReader { proxy in
                                    Capsule()
                                        .fill(LinearGradient(colors: [tint.opacity(0.65), tint], startPoint: .leading, endPoint: .trailing))
                                        .frame(width: proxy.size.width * max(0, min(1, shown)))
                                        .shadow(color: tint.opacity(0.6), radius: 4)
                                }
                            }
                    }
                    .frame(maxWidth: 110)
                    .frame(height: 7)
                    Text(verbatim: "\(quest.progress)/\(quest.target)")
                        .font(AppFont.number(12, weight: .bold))
                        .foregroundStyle(Theme.textSecondary)
                    Text(verbatim: "+\(quest.rewardExp) EXP")
                        .font(AppFont.number(12, weight: .bold))
                        .foregroundStyle(Theme.gold)
                }
            }
            Spacer(minLength: 4)

            if quest.isClaimed {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 24))
                    .foregroundStyle(Theme.success)
                    .transition(.movingParts.pop(Theme.success))
            } else if quest.isCompleted {
                Button("領取") {
                    claimTick += 1
                    withAnimation(.spring(duration: 0.4)) { onClaim() }
                }
                .buttonStyle(PillButtonStyle(filled: true))
                .conditionalEffect(.repeat(.shine(duration: 0.8), every: 2.5), condition: true)
            }
        }
        .padding(14)
        .glassCard(cornerRadius: 20, border: quest.isCompleted && !quest.isClaimed ? [Theme.goldLight, Theme.gold.opacity(0.3), Theme.goldDeep] : nil)
        .changeEffect(.rise(origin: UnitPoint(x: 0.85, y: 0.3)) {
            Text(verbatim: "+\(quest.rewardExp) EXP")
                .font(AppFont.number(16))
                .foregroundStyle(Theme.goldGradient)
        }, value: claimTick)
    }
}

// MARK: - 對話列

private struct ChatRow: View {
    let message: ChatMessage

    var body: some View {
        switch message.role {
        case .user:
            HStack {
                Spacer(minLength: 50)
                Text(message.text)
                    .font(AppFont.ui(16))
                    .foregroundStyle(Theme.ink)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(
                        UnevenRoundedRectangle(topLeadingRadius: 18, bottomLeadingRadius: 18, bottomTrailingRadius: 4, topTrailingRadius: 18, style: .continuous)
                            .fill(Theme.goldGradient)
                    )
            }
        case .doctor:
            HStack(alignment: .top, spacing: 10) {
                DoctorAvatar(size: 36)
                VStack(alignment: .leading, spacing: 6) {
                    if let note = message.toolNote {
                        Label(note, systemImage: "magnifyingglass")
                            .font(AppFont.ui(12))
                            .foregroundStyle(Theme.gold)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(Theme.gold.opacity(0.12)))
                            .transition(.movingParts.pop(Theme.gold))
                    }
                    if message.text.isEmpty && message.isStreaming {
                        TypingDots()
                    } else {
                        Text(message.text)
                            .font(AppFont.story(16))
                            .foregroundStyle(Theme.textPrimary)
                            .textSelection(.enabled)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .background(
                    UnevenRoundedRectangle(topLeadingRadius: 4, bottomLeadingRadius: 18, bottomTrailingRadius: 18, topTrailingRadius: 18, style: .continuous)
                        .fill(Theme.surface.opacity(0.92))
                        .overlay(
                            UnevenRoundedRectangle(topLeadingRadius: 4, bottomLeadingRadius: 18, bottomTrailingRadius: 18, topTrailingRadius: 18, style: .continuous)
                                .strokeBorder(Theme.border, lineWidth: 1)
                        )
                )
                Spacer(minLength: 30)
            }
        }
    }
}

struct TypingDots: View {
    @State private var phase = 0

    var body: some View {
        HStack(spacing: 5) {
            ForEach(0..<3, id: \.self) { index in
                Circle()
                    .fill(Theme.gold)
                    .frame(width: 7, height: 7)
                    .opacity(phase == index ? 1 : 0.3)
                    .scaleEffect(phase == index ? 1.2 : 0.9)
            }
        }
        .padding(.vertical, 6)
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(0.3))
                withAnimation(.easeInOut(duration: 0.25)) { phase = (phase + 1) % 3 }
            }
        }
    }
}
