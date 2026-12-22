import Testing
import Foundation
@testable import Omnidex

struct CheckInTests {
    private let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Taipei")!
        return c
    }()

    private func day(_ d: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: d, hour: 10))!
    }

    @Test func firstEverCheckInIsDayOne() {
        let status = CheckIn.status(lastKey: nil, streak: 0, today: day(10), calendar: calendar)
        #expect(status.canClaim)
        #expect(status.todayInCycle == 1)
        #expect(status.streakAfterClaim == 1)
        #expect(status.claimedInCycle == 0)
    }

    @Test func consecutiveDayContinuesStreak() {
        let yesterday = Progression.dateKey(day(9), calendar: calendar)
        let status = CheckIn.status(lastKey: yesterday, streak: 3, today: day(10), calendar: calendar)
        #expect(status.canClaim)
        #expect(status.streakAfterClaim == 4)
        #expect(status.todayInCycle == 4)
        #expect(status.claimedInCycle == 3)
    }

    @Test func missedDayResetsToDayOne() {
        let twoDaysAgo = Progression.dateKey(day(8), calendar: calendar)
        let status = CheckIn.status(lastKey: twoDaysAgo, streak: 5, today: day(10), calendar: calendar)
        #expect(status.canClaim)
        #expect(status.streakAfterClaim == 1)
        #expect(status.todayInCycle == 1)
    }

    @Test func alreadyClaimedToday() {
        let today = Progression.dateKey(day(10), calendar: calendar)
        let status = CheckIn.status(lastKey: today, streak: 7, today: day(10), calendar: calendar)
        #expect(!status.canClaim)
        #expect(status.claimedInCycle == 7)
    }

    @Test func cycleWrapsAfterSevenDays() {
        let yesterday = Progression.dateKey(day(9), calendar: calendar)
        let status = CheckIn.status(lastKey: yesterday, streak: 7, today: day(10), calendar: calendar)
        #expect(status.streakAfterClaim == 8)
        #expect(status.todayInCycle == 1)
    }

    @Test func daySevenIsTheBigPrize() {
        let big = CheckIn.reward(day: 7)
        #expect(big.isBig)
        for d in 1...6 { #expect(CheckIn.reward(day: d).exp < big.exp) }
    }
}

struct TowerTests {
    private let templates = GameContent.demoSpecies + GameContent.npcSpecies

    @Test func sameFloorAlwaysSameTeam() {
        let a = Tower.team(floor: 12, templates: templates).map(\.name)
        let b = Tower.team(floor: 12, templates: templates).map(\.name)
        #expect(a == b)
        #expect(a.count == 3)
        #expect(Set(a).count == 3)
    }

    @Test func levelsRiseAndCap() {
        var previous = 0
        for floor in 1...Tower.maxFloor {
            let level = Tower.level(for: floor)
            #expect(level >= previous)
            #expect(level <= Progression.maxLevel)
            previous = level
        }
    }

    @Test func earlyFloorsAvoidHighRarity() {
        for floor in 1...9 where !Tower.isBoss(floor) {
            let team = Tower.team(floor: floor, templates: templates)
            #expect(team.allSatisfy { $0.rarity <= .rare })
        }
    }

    @Test func bossLeadIsShinyAndStrong() {
        let team = Tower.team(floor: 10, templates: templates)
        #expect(team[0].isShiny)
        #expect(team[0].rarity >= .epic)
        #expect(team[0].level > team[1].level)
    }

    @Test func bossFloorsGiveCandy() {
        #expect(Tower.reward(floor: 3).candies == 0)
        #expect(Tower.reward(floor: 5).candies >= 1)
        #expect(Tower.reward(floor: 10).candies > Tower.reward(floor: 5).candies)
    }
}

struct AchievementTests {
    @Test func nothingUnlockedAtStart() {
        #expect(Achievement.newlyUnlocked(stats: AchievementStats(), unlocked: []).isEmpty)
    }

    @Test func unlocksWhenMetAndOnlyOnce() {
        var stats = AchievementStats()
        stats.captured = 1
        stats.collected = 10
        let first = Achievement.newlyUnlocked(stats: stats, unlocked: [])
        #expect(first.contains(.firstCapture))
        #expect(first.contains(.collect10))
        #expect(!first.contains(.collect30))
        let again = Achievement.newlyUnlocked(stats: stats, unlocked: Set(first.map(\.rawValue)))
        #expect(again.isEmpty)
    }

    @Test func progressIsClamped() {
        var stats = AchievementStats()
        stats.wins = 250
        #expect(Achievement.wins100.progress(in: stats) == 1)
        stats.wins = 10
        #expect(Achievement.wins20.progress(in: stats) == 0.5)
    }

    @Test func gridTargetMatchesAllCombinations() {
        #expect(Achievement.grid48.target == Element.allCases.count * Material.allCases.count)
    }

    @Test func everyAchievementHasACategoryAndPositiveTarget() {
        for achievement in Achievement.allCases {
            #expect(achievement.target > 0)
            #expect(Achievement.Category.allCases.contains(achievement.category))
        }
    }
}
