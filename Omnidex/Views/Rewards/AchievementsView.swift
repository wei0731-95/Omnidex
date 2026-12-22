import SwiftUI
import Pow

/// 成就徽章牆
struct AchievementsView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var selected: Achievement?
    @State private var stats = AchievementStats()

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        let unlockedCount = Achievement.allCases.filter { app.isUnlocked($0) }.count
        let total = Achievement.allCases.count
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                ScreenHeader(eyebrow: "ACHIEVEMENTS", title: String(localized: "成就")) {
                    VStack(alignment: .trailing, spacing: 0) {
                        HStack(alignment: .firstTextBaseline, spacing: 2) {
                            Text(verbatim: "\(unlockedCount)").font(AppFont.number(30)).foregroundStyle(Theme.textPrimary)
                            Text(verbatim: "/\(total)").font(AppFont.number(16)).foregroundStyle(Theme.textSecondary)
                        }
                        Text("已解鎖").font(AppFont.ui(13)).foregroundStyle(Theme.textSecondary)
                    }
                }

                tierSummary

                ForEach(Achievement.Category.allCases) { category in
                    VStack(alignment: .leading, spacing: 12) {
                        SectionTitle(title: String(localized: category.title))
                        LazyVGrid(columns: columns, spacing: 16) {
                            ForEach(Achievement.allCases.filter { $0.category == category }) { achievement in
                                Button {
                                    Haptics.selection()
                                    selected = achievement
                                } label: {
                                    tile(achievement)
                                }
                                .buttonStyle(PressableStyle())
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 30)
        }
        .clearNavigationBackground()
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden()
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button { dismiss() } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(Theme.textPrimary)
                }
                .accessibilityLabel(Text("返回"))
            }
        }
        .sheet(item: $selected) { achievement in
            AchievementDetailSheet(achievement: achievement, stats: stats)
                .presentationDetents([.height(380)])
                .themedSheetBackground()
        }
        .onAppear { stats = app.achievementStats() }
    }

    private var tierSummary: some View {
        HStack(spacing: 10) {
            ForEach([AchievementTier.gold, .silver, .bronze], id: \.self) { tier in
                let all = Achievement.allCases.filter { $0.tier == tier }
                let done = all.filter { app.isUnlocked($0) }.count
                HStack(spacing: 8) {
                    Hexagon()
                        .fill(AngularGradient(colors: tier.colors + [tier.colors[0]], center: .center))
                        .frame(width: 22, height: 24)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(tier.name).font(AppFont.ui(11)).foregroundStyle(Theme.textSecondary)
                        Text(verbatim: "\(done)/\(all.count)").font(AppFont.number(15)).foregroundStyle(Theme.textPrimary)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity)
                .glassCard(cornerRadius: 16)
            }
        }
    }

    private func tile(_ achievement: Achievement) -> some View {
        let unlocked = app.isUnlocked(achievement)
        return VStack(spacing: 8) {
            AchievementMedal(achievement: achievement, unlocked: unlocked, progress: achievement.progress(in: stats), size: 62)
            Text(achievement.title)
                .font(AppFont.title(13))
                .foregroundStyle(unlocked ? Theme.textPrimary : Theme.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            if unlocked {
                Text(achievement.tier.name)
                    .font(AppFont.ui(11))
                    .foregroundStyle(achievement.tier.glow)
            } else {
                Text(verbatim: "\(min(achievement.value(in: stats), achievement.target))/\(achievement.target)")
                    .font(AppFont.number(11, weight: .semibold))
                    .foregroundStyle(Theme.textTertiary)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .glassCard(cornerRadius: 18, border: unlocked ? [achievement.tier.glow.opacity(0.6), Theme.border.opacity(0.4)] : nil)
    }
}

private struct AchievementDetailSheet: View {
    let achievement: Achievement
    let stats: AchievementStats
    @Environment(AppModel.self) private var app

    var body: some View {
        let unlockedAt = app.trainer.achievements[achievement.rawValue]
        VStack(spacing: 14) {
            AchievementMedal(achievement: achievement, unlocked: unlockedAt != nil, progress: achievement.progress(in: stats), size: 96)
                .padding(.top, 28)
            VStack(spacing: 4) {
                Text(achievement.title)
                    .font(AppFont.display(24))
                    .foregroundStyle(Theme.textPrimary)
                Text(achievement.detail)
                    .font(AppFont.ui(15))
                    .foregroundStyle(Theme.textSecondary)
                    .multilineTextAlignment(.center)
            }
            if let unlockedAt {
                Label {
                    Text("\(unlockedAt.formatted(date: .abbreviated, time: .omitted)) 解鎖")
                } icon: {
                    Image(systemName: "checkmark.seal.fill")
                }
                .font(AppFont.title(13))
                .foregroundStyle(Theme.success)
            } else {
                ProgressView(value: achievement.progress(in: stats))
                    .tint(achievement.tier.glow)
                    .frame(width: 180)
                Text(verbatim: "\(min(achievement.value(in: stats), achievement.target)) / \(achievement.target)")
                    .font(AppFont.number(13, weight: .semibold))
                    .foregroundStyle(Theme.textSecondary)
            }
            HStack(spacing: 12) {
                Text("獎勵").font(AppFont.ui(13)).foregroundStyle(Theme.textTertiary)
                Text(verbatim: "+\(achievement.tier.rewardExp) EXP")
                    .font(AppFont.number(14))
                    .foregroundStyle(Theme.goldGradient)
                if achievement.tier.rewardCandies > 0 {
                    CandyCount(count: achievement.tier.rewardCandies, size: 14)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(Capsule().fill(Color.white.opacity(0.06)))
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 24)
    }
}

// MARK: - 解鎖橫幅

struct AchievementBanner: View {
    let batch: [Achievement]
    @State private var spin = false

    var body: some View {
        let lead = batch[0]
        HStack(spacing: 14) {
            AchievementMedal(achievement: lead, unlocked: true, size: 50)
                .rotation3DEffect(.degrees(spin ? 360 : 0), axis: (x: 0, y: 1, z: 0))
            VStack(alignment: .leading, spacing: 2) {
                Text("成就解鎖！")
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .tracking(1.5)
                    .foregroundStyle(lead.tier.glow)
                Group {
                    if batch.count == 1 {
                        Text(lead.title)
                    } else {
                        Text("解鎖了 \(batch.count) 個成就")
                    }
                }
                .font(AppFont.title(17))
                .foregroundStyle(Theme.textPrimary)
                HStack(spacing: 8) {
                    Text(verbatim: "+\(batch.reduce(0) { $0 + $1.tier.rewardExp }) EXP")
                        .font(AppFont.number(13))
                        .foregroundStyle(Theme.goldGradient)
                    let candies = batch.reduce(0) { $0 + $1.tier.rewardCandies }
                    if candies > 0 { CandyCount(count: candies, size: 12) }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.bgTop.opacity(0.72)))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(LinearGradient(colors: [lead.tier.glow, lead.tier.glow.opacity(0.2)], startPoint: .leading, endPoint: .trailing), lineWidth: 1.2)
        }
        .shadow(color: lead.tier.glow.opacity(0.35), radius: 18, y: 6)
        .padding(.horizontal, 16)
        .onAppear {
            withAnimation(.spring(duration: 1.1, bounce: 0.2).delay(0.15)) { spin = true }
        }
        .accessibilityElement(children: .combine)
    }
}
