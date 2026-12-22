import Foundation

/// 背包內鬥的結算：經驗值（每天有上限）、猜勝負的糖果、戰績
extension AppModel {

    struct BrawlResult {
        var winnerExp: Int
        var loserExp: Int
        var levelUps: [(name: String, level: Int)]
        /// nil：沒有押；true/false：猜中、沒猜中
        var pickCorrect: Bool?
        var candies: Int
        /// 猜中了，但今天的內鬥糖果已經拿滿
        var candyCapped: Bool
        /// 今天還剩幾場有經驗
        var rewardedLeft: Int
    }

    struct BrawlChampionResult {
        var exp: Int
        var levelUp: Int?
        var pickCorrect: Bool?
        var candies: Int
        var candyCapped: Bool
    }

    /// 今天還剩幾場內鬥有經驗
    var brawlMatchesLeftToday: Int {
        guard trainer.brawlDayKey == Progression.dateKey(.now) else { return Brawl.dailyRewardedMatches }
        return max(0, Brawl.dailyRewardedMatches - trainer.brawlMatchesToday)
    }

    /// 今天還能從內鬥拿幾顆糖果
    var brawlCandiesLeftToday: Int {
        guard trainer.brawlDayKey == Progression.dateKey(.now) else { return Brawl.dailyCandyCap }
        return max(0, Brawl.dailyCandyCap - trainer.brawlCandiesToday)
    }

    func brawlRecord(for id: String) -> BrawlRecord {
        trainer.brawlRecords[id] ?? BrawlRecord()
    }

    /// 換日就把今天的場數、糖果歸零
    private func rollBrawlDay() {
        let today = Progression.dateKey(.now)
        guard trainer.brawlDayKey != today else { return }
        updateTrainer {
            $0.brawlDayKey = today
            $0.brawlMatchesToday = 0
            $0.brawlCandiesToday = 0
        }
    }

    /// 發糖果（受每日上限限制）；回傳（實際發的，是否被上限擋掉）
    private func grantBrawlCandies(_ amount: Int) -> (Int, Bool) {
        guard amount > 0 else { return (0, false) }
        let granted = min(amount, brawlCandiesLeftToday)
        if granted > 0 {
            updateTrainer {
                $0.candies += granted
                $0.brawlCandiesToday += granted
            }
        }
        return (granted, granted < amount)
    }

    /// 一場內鬥打完。`pickedWinner`：玩家押的是不是勝者（沒押傳 nil）。
    func recordBrawl(winner: Monster, loser: Monster, pickedWinner: Bool?, pickCandies: Int) -> BrawlResult {
        rollBrawlDay()
        let rewarded = brawlMatchesLeftToday > 0
        let winnerExp = rewarded ? Brawl.winnerExp : 0
        let loserExp = rewarded ? Brawl.loserExp : 0

        updateTrainer {
            $0.brawlRecords[winner.monsterID, default: BrawlRecord()].wins += 1
            $0.brawlRecords[loser.monsterID, default: BrawlRecord()].losses += 1
            if rewarded { $0.brawlMatchesToday += 1 }
            if pickedWinner == true { $0.brawlCorrectPicks += 1 }
        }

        var levelUps: [(name: String, level: Int)] = []
        if rewarded {
            let before = (winner.level, loser.level)
            grantExp(winnerExp, to: [winner])
            grantExp(loserExp, to: [loser])
            if winner.level > before.0 { levelUps.append((winner.name, winner.level)) }
            if loser.level > before.1 { levelUps.append((loser.name, loser.level)) }
            grantTrainerExp(Brawl.trainerExp)
            afterBrawlExp([winner, loser])
        }

        let (candies, capped) = pickedWinner == true ? grantBrawlCandies(pickCandies) : (0, false)
        if !levelUps.isEmpty { SoundFX.shared.play(.levelUp) }
        evaluateAchievements()
        return BrawlResult(
            winnerExp: winnerExp, loserExp: loserExp, levelUps: levelUps, pickCorrect: pickedWinner,
            candies: candies, candyCapped: capped, rewardedLeft: brawlMatchesLeftToday
        )
    }

    /// 淘汰賽產生冠軍。冠軍的額外經驗不受每日場數限制（一場淘汰賽要打 3～7 場，本來就打不了幾次）。
    func recordBrawlChampion(_ champion: Monster, entrants: Int, pickedChampion: Bool?) -> BrawlChampionResult {
        rollBrawlDay()
        updateTrainer {
            $0.brawlRecords[champion.monsterID, default: BrawlRecord()].titles += 1
            $0.brawlTournaments += 1
            if pickedChampion == true { $0.brawlCorrectPicks += 1 }
        }
        let before = champion.level
        grantExp(Brawl.championExp, to: [champion])
        afterBrawlExp([champion])
        let (candies, capped) = pickedChampion == true
            ? grantBrawlCandies(Brawl.championCandies(entrants: entrants))
            : (0, false)
        if champion.level > before { SoundFX.shared.play(.levelUp) }
        evaluateAchievements()
        return BrawlChampionResult(
            exp: Brawl.championExp, levelUp: champion.level > before ? champion.level : nil,
            pickCorrect: pickedChampion, candies: candies, candyCapped: capped
        )
    }

    /// 經驗值變動後：同步雲端、隊伍戰力、Widget
    private func afterBrawlExp(_ monsters: [Monster]) {
        monsters.forEach(pushToCloud)
        let ids = Set(monsters.map(\.monsterID))
        if trainer.defenseIDs.contains(where: ids.contains) { scheduleSync() }
        if let partnerID = trainer.partnerID, ids.contains(partnerID) { updateWidget() }
    }
}
