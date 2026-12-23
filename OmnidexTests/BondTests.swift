import Foundation
import Testing
@testable import Omnidex

@Suite("好感度與任務寶箱")
struct BondTests {
    @Test func levelsFollowThresholds() {
        #expect(Bond.level(points: 0) == 1)
        #expect(Bond.level(points: 11) == 1)
        #expect(Bond.level(points: 12) == 2)
        #expect(Bond.level(points: 79) == 3)
        #expect(Bond.level(points: 80) == 4)
        #expect(Bond.level(points: 150) == 5)
        #expect(Bond.level(points: 9_999) == Bond.maxLevel)
        #expect(Bond.thresholds.count == Bond.maxLevel)
    }

    @Test func progressStaysInRange() {
        for points in 0...200 {
            let value = Bond.progress(points: points)
            #expect((0...1).contains(value))
        }
        #expect(Bond.progress(points: 0) == 0)
        #expect(Bond.progress(points: 6) == 0.5)
        #expect(Bond.progress(points: 12) == 0)
        #expect(Bond.progress(points: 150) == 1)
    }

    @Test func everyLevelUpGivesCandy() {
        #expect(Bond.reward(level: 1) == 0)
        for level in 2...Bond.maxLevel { #expect(Bond.reward(level: level) > 0) }
    }

    @Test func chestOpensOncePerDay() {
        #expect(QuestChest.state(claimed: 1, total: 3, openedKey: nil, today: "2026-12-23") == .locked(claimed: 1, total: 3))
        #expect(QuestChest.state(claimed: 3, total: 3, openedKey: nil, today: "2026-12-23") == .ready)
        #expect(QuestChest.state(claimed: 3, total: 3, openedKey: "2026-12-23", today: "2026-12-23") == .opened)
        #expect(QuestChest.state(claimed: 3, total: 3, openedKey: "2026-12-22", today: "2026-12-23") == .ready)
        // 任務還沒產生時不能開
        #expect(QuestChest.state(claimed: 0, total: 0, openedKey: nil, today: "2026-12-23") == .locked(claimed: 0, total: 0))
    }

    @Test func oldSavesStillLoad() throws {
        let old = Data(#"{"name":"小測","exp":120,"candies":4}"#.utf8)
        let trainer = try JSONDecoder().decode(TrainerData.self, from: old)
        #expect(trainer.candies == 4)
        #expect(trainer.bondPoints.isEmpty)
        #expect(trainer.bondPetsToday == 0)
        #expect(trainer.questChestKey == nil)

        var changed = trainer
        changed.bondPoints["a"] = 37
        changed.questChestKey = "2026-12-23"
        let copy = try JSONDecoder().decode(TrainerData.self, from: JSONEncoder().encode(changed))
        #expect(copy == changed)
    }
}
