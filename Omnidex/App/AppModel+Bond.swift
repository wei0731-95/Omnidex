import SwiftUI

/// 夥伴好感度與任務寶箱
extension AppModel {

    // MARK: 好感度

    struct BondGain: Equatable {
        var points: Int
        /// 剛好升級時是新的等級
        var newLevel: Int?
    }

    func bondPoints(of monster: Monster) -> Int { trainer.bondPoints[monster.monsterID] ?? 0 }
    func bondLevel(of monster: Monster) -> Int { Bond.level(points: bondPoints(of: monster)) }

    /// 今天摸摸還能加幾次好感
    var petsLeftToday: Int {
        trainer.bondDayKey == Progression.dateKey(.now) ? max(0, Bond.dailyPets - trainer.bondPetsToday) : Bond.dailyPets
    }

    /// 摸摸：每天前幾次會加好感
    @discardableResult
    func pet(_ monster: Monster) -> BondGain {
        let today = Progression.dateKey(.now)
        guard petsLeftToday > 0 else { return BondGain(points: 0) }
        updateTrainer {
            if $0.bondDayKey != today {
                $0.bondDayKey = today
                $0.bondPetsToday = 0
            }
            $0.bondPetsToday += 1
        }
        return addBond(Bond.petPoints, to: monster)
    }

    /// 加好感點數；第一次升到新的等級會送糖果
    @discardableResult
    func addBond(_ points: Int, to monster: Monster) -> BondGain {
        let id = monster.monsterID
        let before = trainer.bondPoints[id] ?? 0
        let after = min(Bond.thresholds[Bond.maxLevel - 1], before + points)
        guard after > before else { return BondGain(points: 0) }
        let oldLevel = Bond.level(points: before), newLevel = Bond.level(points: after)
        let candies = newLevel > oldLevel ? ((oldLevel + 1)...newLevel).reduce(0) { $0 + Bond.reward(level: $1) } : 0
        updateTrainer {
            $0.bondPoints[id] = after
            $0.candies += candies
        }
        guard newLevel > oldLevel else { return BondGain(points: after - before) }
        SoundFX.shared.play(.rareReveal)
        Haptics.success()
        showToast(
            icon: "heart.circle.fill",
            title: String(localized: "和\(monster.name)的關係變成「\(Bond.title(level: newLevel))」了！"),
            message: String(localized: "獲得 \(candies) 顆經驗糖果"),
            tint: Color(hex: 0xFF8FC8)
        )
        return BondGain(points: after - before, newLevel: newLevel)
    }

    // MARK: 任務寶箱

    var questChestState: QuestChest.State {
        let quests = todaysQuests()
        return QuestChest.state(
            claimed: quests.filter(\.isClaimed).count, total: quests.count,
            openedKey: trainer.questChestKey, today: Progression.dateKey(.now)
        )
    }

    /// 今天的任務都領完才能開；回傳拿到幾顆糖果
    @discardableResult
    func openQuestChest() -> Int? {
        guard questChestState == .ready else { return nil }
        updateTrainer {
            $0.questChestKey = Progression.dateKey(.now)
            $0.candies += QuestChest.candies
        }
        SoundFX.shared.play(.legendary)
        Haptics.success()
        return QuestChest.candies
    }
}
