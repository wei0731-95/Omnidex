import SwiftUI
import ConfettiSwiftUI
import Pow

/// 每日簽到：7 天一輪，第 7 天大獎
struct CheckInSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var confetti = 0
    @State private var claimed: CheckIn.Reward?
    @State private var stampDay: Int?
    @State private var burst = 0
    @State private var shake = 0

    var body: some View {
        let status = app.checkInStatus
        VStack(spacing: 18) {
            VStack(spacing: 6) {
                Text("DAILY")
                    .font(.system(size: 13, weight: .heavy, design: .rounded))
                    .tracking(4)
                    .foregroundStyle(Theme.goldGradient)
                Text("每日簽到")
                    .font(AppFont.display(30))
                    .foregroundStyle(Theme.textPrimary)
                Text(streakText(status))
                    .font(AppFont.ui(14))
                    .foregroundStyle(Theme.textSecondary)
                    .contentTransition(.numericText())
            }
            .padding(.top, 26)

            RewardShowcase(reward: claimed ?? CheckIn.reward(day: status.todayInCycle), isClaimed: !status.canClaim, burst: burst)
                .frame(minHeight: 84, maxHeight: 150)

            // 每列切成左右兩半，第 7 天剛好佔兩格寬
            VStack(spacing: 10) {
                HStack(spacing: 10) {
                    HStack(spacing: 10) { cell(1, status: status); cell(2, status: status) }
                        .frame(maxWidth: .infinity)
                    HStack(spacing: 10) { cell(3, status: status); cell(4, status: status) }
                        .frame(maxWidth: .infinity)
                }
                HStack(spacing: 10) {
                    HStack(spacing: 10) { cell(5, status: status); cell(6, status: status) }
                        .frame(maxWidth: .infinity)
                    cell(7, status: status)
                        .frame(maxWidth: .infinity)
                }
            }

            Spacer(minLength: 0)

            VStack(spacing: 10) {
                if status.canClaim {
                    Button("領取今日獎勵") { claim() }
                        .buttonStyle(GoldButtonStyle())
                        .shineSweep(cornerRadius: 27, period: 3, opacity: 0.45)
                } else {
                    Button(claimed == nil ? "今天已簽到，明天再來！" : "太棒了！") { dismiss() }
                        .buttonStyle(GhostButtonStyle())
                }
                HStack(spacing: 6) {
                    CandyIcon(size: 13)
                    Text("經驗糖果可以在物靈的詳細頁餵給牠，一顆 +\(ExpCandy.exp) EXP。")
                        .font(AppFont.ui(12))
                        .foregroundStyle(Theme.textTertiary)
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 16)
        // 印章蓋下去時整張紙震一下
        .keyframeAnimator(initialValue: CGFloat.zero, trigger: shake) { content, y in
            content.offset(y: y)
        } keyframes: { _ in
            KeyframeTrack {
                CubicKeyframe(7, duration: 0.05)
                CubicKeyframe(-5, duration: 0.07)
                CubicKeyframe(3, duration: 0.07)
                SpringKeyframe(0, duration: 0.2)
            }
        }
        .confettiCannon(trigger: $confetti, num: 60, colors: [Theme.gold, Theme.goldLight, Color(hex: 0xFF8FC8), .white], confettiSize: 9, rainHeight: 600, radius: 320)
    }

    private func streakText(_ status: CheckIn.Status) -> String {
        let streak = status.canClaim ? status.streakAfterClaim - 1 : status.streakAfterClaim
        return streak > 0
            ? String(localized: "已連續簽到 \(streak) 天")
            : String(localized: "連續簽到 7 天可以拿到大獎")
    }

    private func cell(_ day: Int, status: CheckIn.Status) -> some View {
        let reward = CheckIn.reward(day: day)
        let isClaimed = day <= status.claimedInCycle
        let isToday = status.canClaim && day == status.todayInCycle
        let isBig = day == CheckIn.cycle
        return VStack(spacing: 6) {
            Text("第 \(day) 天")
                .font(AppFont.title(12))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(isToday ? Theme.ink : Theme.textSecondary)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Capsule().fill(isToday ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(Color.white.opacity(0.06))))
            ZStack {
                if reward.candies > 0 {
                    if isBig {
                        HStack(spacing: -10) {
                            CandyIcon(size: 22).rotationEffect(.degrees(-18))
                            CandyIcon(size: 26)
                            CandyIcon(size: 22).rotationEffect(.degrees(18))
                        }
                    } else {
                        CandyIcon(size: 24)
                    }
                } else {
                    Image(systemName: "star.fill")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(Theme.goldGradient)
                }
            }
            .frame(height: 34)
            VStack(spacing: 0) {
                Text(verbatim: "+\(reward.exp)")
                    .font(AppFont.number(14))
                    .foregroundStyle(Theme.textPrimary)
                if reward.candies > 0 {
                    Text(verbatim: "×\(reward.candies)")
                        .font(AppFont.number(11, weight: .bold))
                        .foregroundStyle(Color(hex: 0xFFB3DA))
                } else {
                    Text(verbatim: "EXP")
                        .font(AppFont.number(11, weight: .bold))
                        .foregroundStyle(Theme.textTertiary)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(isBig
                      ? AnyShapeStyle(LinearGradient(colors: [Theme.gold.opacity(0.22), Color(hex: 0xB45CE0).opacity(0.18)], startPoint: .topLeading, endPoint: .bottomTrailing))
                      : AnyShapeStyle(Theme.surface.opacity(0.85)))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(isToday ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(Theme.border), lineWidth: isToday ? 2 : 1)
        }
        .shadow(color: isToday ? Theme.gold.opacity(0.45) : .clear, radius: 10)
        .overlay {
            if isClaimed {
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.black.opacity(0.45))
                    StampMark(slams: stampDay == day)
                }
                .transition(.opacity)
            }
        }
        .shineSweep(isToday || (isBig && !isClaimed), cornerRadius: 16, period: isBig ? 5 : 3.2, opacity: 0.32)
        .entrance(day)
        // 先合併成一個朗讀元素再加特效：Pow 的粒子層比格子大很多，
        // 放在後面會讓 VoiceOver 的框框蓋住整個畫面
        .accessibilityElement(children: .combine)
        .changeEffect(.spray(origin: .center) {
            Image(systemName: "sparkle").foregroundStyle(Theme.goldLight)
        }, value: stampDay == day)
    }

    private func claim() {
        let day = app.checkInStatus.todayInCycle
        guard let reward = withAnimation(.spring(duration: 0.5, bounce: 0.4), { app.claimCheckIn() }) else { return }
        withAnimation(.spring(duration: 0.5, bounce: 0.4)) {
            claimed = reward
            stampDay = day
        }
        Task {
            // 印章落到紙上的瞬間才震動、噴彩帶
            try? await Task.sleep(for: .seconds(Motion.isReduced ? 0 : StampMark.fall))
            Haptics.heavy()
            if !Motion.isReduced { shake += 1 }
            burst += 1
            confetti += 1
        }
    }
}

/// 簽到印章：從上面重重蓋下來，最後微微歪一邊
private struct StampMark: View {
    static let fall = 0.2
    /// 剛剛才簽的才有動畫，之前簽的直接顯示
    var slams: Bool
    @State private var landed = false

    var body: some View {
        Image(systemName: "checkmark.seal.fill")
            .font(.system(size: 34, weight: .bold))
            .foregroundStyle(Theme.goldGradient)
            .shadow(color: Theme.gold.opacity(landed ? 0.6 : 0), radius: 6)
            .scaleEffect(landed ? 1 : 3.2)
            .rotationEffect(.degrees(landed ? -12 : 24))
            .opacity(landed ? 1 : 0)
            .onAppear {
                guard slams, !Motion.isReduced else { landed = true; return }
                withAnimation(.easeIn(duration: Self.fall)) { landed = true }
            }
    }
}

/// 今天的獎勵：光芒前面放大展示
private struct RewardShowcase: View {
    var reward: CheckIn.Reward
    var isClaimed: Bool
    var burst: Int
    @State private var float = false

    var body: some View {
        ZStack {
            LightRays(color: Theme.gold, count: 14)
                .frame(width: 300, height: 300)
                .mask(RadialGradient(colors: [.black, .clear], center: .center, startRadius: 10, endRadius: 140))
                .opacity(isClaimed ? 0.35 : 0.75)
            BurstParticles(color: Theme.gold, trigger: burst)
                .frame(width: 320, height: 320)
            VStack(spacing: 10) {
                HStack(spacing: 22) {
                    Image(systemName: "star.fill")
                        .font(.system(size: 46, weight: .bold))
                        .foregroundStyle(Theme.goldGradient)
                        .shadow(color: Theme.gold.opacity(0.7), radius: 12)
                        .rotationEffect(.degrees(float ? 8 : -8))
                    if reward.candies > 0 {
                        CandyIcon(size: 44)
                            .rotationEffect(.degrees(float ? -10 : 6))
                    }
                }
                .offset(y: float ? -5 : 5)
                HStack(spacing: 14) {
                    HStack(spacing: 3) {
                        Text(verbatim: "+")
                        CountUp(value: reward.exp, delay: 0.2)
                        Text(verbatim: "EXP")
                    }
                    .font(AppFont.number(22))
                    .foregroundStyle(Theme.goldGradient)
                    if reward.candies > 0 {
                        Text(verbatim: "×\(reward.candies)")
                            .font(AppFont.number(22))
                            .foregroundStyle(Color(hex: 0xFFB3DA))
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .onAppear {
            guard !Motion.isReduced else { return }
            withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) { float = true }
        }
    }
}
