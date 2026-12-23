import SwiftUI
import SwiftData

/// 簽到、經驗糖果、挑戰塔、成就
extension AppModel {

    // MARK: 每日簽到

    var checkInStatus: CheckIn.Status {
        CheckIn.status(lastKey: trainer.lastCheckInKey, streak: trainer.checkInStreak)
    }

    /// 領今天的簽到獎勵；今天領過就回傳 nil
    @discardableResult
    func claimCheckIn() -> CheckIn.Reward? {
        let status = checkInStatus
        guard status.canClaim else { return nil }
        let reward = CheckIn.reward(day: status.todayInCycle)
        updateTrainer {
            $0.lastCheckInKey = Progression.dateKey(.now)
            $0.checkInStreak = status.streakAfterClaim
            $0.checkInTotal += 1
            $0.candies += reward.candies
        }
        grantTrainerExp(reward.exp)
        SoundFX.shared.play(.levelUp)
        Haptics.success()
        evaluateAchievements()
        scheduleSync()
        return reward
    }

    // MARK: 經驗糖果

    /// 餵一顆糖果；回傳升了幾級，沒糖果或已滿級回傳 nil
    @discardableResult
    func useCandy(on monster: Monster) -> Int? {
        guard trainer.candies > 0, monster.level < Progression.maxLevel else { return nil }
        updateTrainer { $0.candies -= 1 }
        let gained = grantExp(ExpCandy.exp, to: [monster])[monster.monsterID] ?? 0
        addBond(Bond.candyPoints, to: monster)
        if gained > 0 { SoundFX.shared.play(.levelUp) } else { SoundFX.shared.play(.heal) }
        if trainer.partnerID == monster.monsterID { updateWidget() }
        if defenseTeam.contains(where: { $0.monsterID == monster.monsterID }) { scheduleSync() }
        candyPushTask?.cancel()
        let id = monster.monsterID
        // 連點好幾顆時只在停手後同步一次
        candyPushTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled, let self, let monster = self.monster(id: id) else { return }
            self.pushToCloud(monster)
        }
        if gained > 0 { evaluateAchievements() }
        return gained
    }

    // MARK: 挑戰塔

    /// 下一層（還沒通過的最低樓層）
    var nextTowerFloor: Int { min(Tower.maxFloor, trainer.towerBest + 1) }
    var isTowerComplete: Bool { trainer.towerBest >= Tower.maxFloor }

    /// 第一次通過該層時給獎勵
    func clearTowerFloor(_ floor: Int) -> Tower.Reward? {
        guard floor == trainer.towerBest + 1, floor <= Tower.maxFloor else { return nil }
        let reward = Tower.reward(floor: floor)
        updateTrainer {
            $0.towerBest = floor
            $0.candies += reward.candies
        }
        grantTrainerExp(reward.exp)
        evaluateAchievements()
        scheduleSync()
        return reward
    }

    static func towerSetup(floor: Int) -> BattleSetup {
        let boss = Tower.isBoss(floor)
        return BattleSetup(
            opponentName: String(localized: "挑戰塔 第 \(floor) 層"),
            opponentTitle: boss ? String(localized: "守關者") : String(localized: "塔中對手"),
            kind: .npc, uid: nil,
            initial: "\(floor)",
            color: boss ? Element.dark.color : Element.water.color,
            team: Tower.team(floor: floor, templates: GameContent.demoSpecies + GameContent.npcSpecies),
            towerFloor: floor
        )
    }

    // MARK: 成就

    func achievementStats() -> AchievementStats {
        let all = allMonsters()
        let own = all.filter { $0.receivedFrom == nil }
        var s = AchievementStats()
        s.captured = own.count
        s.collected = all.count
        s.elements = Set(all.map(\.elementRaw)).count
        s.materials = Set(all.map(\.materialRaw)).count
        s.gridCells = Set(all.map { $0.elementRaw + "|" + $0.materialRaw }).count
        s.epicOrAbove = all.filter { $0.rarity >= .epic }.count
        s.legendary = all.filter { $0.rarity == .legendary }.count
        s.shiny = all.filter(\.isShiny).count
        s.maxLevel = all.map(\.level).max() ?? 0
        s.maxStage = all.map(\.evolutionStage).max() ?? 0
        s.evolutions = all.reduce(0) { $0 + $1.evolutionStage }
        s.wins = trainer.wins
        let doctor = OpponentKind.doctor.rawValue
        s.doctorWins = (try? context?.fetchCount(FetchDescriptor<BattleLog>(
            predicate: #Predicate { $0.opponentKindRaw == doctor && $0.didWin && !$0.isDefense }
        ))) ?? 0
        s.towerBest = trainer.towerBest
        s.captureStreak = Progression.streak(captureDates: own.map(\.capturedAt))
        s.checkInStreak = trainer.checkInStreak
        s.checkInTotal = trainer.checkInTotal
        let calendar = Calendar.current
        s.nightCaptures = own.filter {
            let hour = calendar.component(.hour, from: $0.capturedAt)
            return hour >= 22 || hour < 5
        }.count
        s.places = Set(own.compactMap(\.placeName)).count
        s.weathers = Set(own.compactMap(\.weatherRaw)).count
        s.friends = (try? context?.fetchCount(FetchDescriptor<Friend>())) ?? 0
        s.giftsSent = trainer.giftsSent
        s.brawlCorrectPicks = trainer.brawlCorrectPicks
        s.brawlTournaments = trainer.brawlTournaments
        return s
    }

    /// 檢查有沒有新達成的成就：發獎勵、排進解鎖橫幅
    func evaluateAchievements() {
        guard context != nil else { return }
        let newly = Achievement.newlyUnlocked(stats: achievementStats(), unlocked: Set(trainer.achievements.keys))
        guard !newly.isEmpty else { return }
        let exp = newly.reduce(0) { $0 + $1.tier.rewardExp }
        let candies = newly.reduce(0) { $0 + $1.tier.rewardCandies }
        updateTrainer {
            for achievement in newly { $0.achievements[achievement.rawValue] = .now }
            $0.candies += candies
        }
        grantTrainerExp(exp)
        achievementBanners.append(newly.sorted { $0.tier > $1.tier })
    }

    func isUnlocked(_ achievement: Achievement) -> Bool {
        trainer.achievements[achievement.rawValue] != nil
    }
}
