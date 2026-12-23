import Testing
import Foundation
@testable import Omnidex

struct ElementTests {
    @Test func cycleBeatsNextElement() {
        #expect(Element.fire.multiplier(against: .wind) == 1.5)
        #expect(Element.wind.multiplier(against: .thunder) == 1.5)
        #expect(Element.thunder.multiplier(against: .water) == 1.5)
        #expect(Element.water.multiplier(against: .fire) == 1.5)
    }

    @Test func reverseIsResisted() {
        #expect(Element.wind.multiplier(against: .fire) == 0.75)
        #expect(Element.fire.multiplier(against: .water) == 0.75)
    }

    @Test func lightAndDarkBeatEachOther() {
        #expect(Element.light.multiplier(against: .dark) == 1.5)
        #expect(Element.dark.multiplier(against: .light) == 1.5)
    }

    @Test func unrelatedIsNeutral() {
        #expect(Element.fire.multiplier(against: .light) == 1.0)
        #expect(Element.fire.multiplier(against: .fire) == 1.0)
    }
}

struct AttributeEngineTests {
    @Test(arguments: [
        ("scissors", Material.metal),
        ("slipper", .fabric),
        ("mug", .glassCeramic),
        ("cupcake", .food),          // 食物排在杯子前面，cupcake 不會被當成 cup
        ("laptop", .electronic),
        ("computer_keyboard", .electronic),
        ("notebook", .paperWood),
        ("flower", .plant),
        // 以前比對片段會猜錯的：tableware 有 table、clock 有 lock、strawberry 有 straw、stool 有 tool
        ("tableware", .glassCeramic),
        ("clock", .electronic),
        ("strawberry", .food),
        ("stool", .paperWood),
        ("bagel", .food),
        ("computer_mouse", .electronic),
        ("drinking_glass", .glassCeramic),
        ("straw_drinking", .plastic),
        ("shoes", .fabric),
    ])
    func materialLookup(label: String, expected: Material) {
        #expect(AttributeEngine.material(for: label) == expected)
    }

    @Test func unknownLabelReturnsNil() {
        #expect(AttributeEngine.material(for: "zxqv") == nil)
    }

    @Test func genericLabelsAreSkipped() {
        let labels = [
            VisionLabel(identifier: "indoor", confidence: 0.95),
            VisionLabel(identifier: "slipper", confidence: 0.7),
        ]
        #expect(AttributeEngine.bestLabel(from: labels) == "slipper")
    }

    /// 實際拍一個馬克杯，Vision 給的前三名
    @Test func specificLabelBeatsBroadOne() {
        let labels = [
            VisionLabel(identifier: "tableware", confidence: 0.86),
            VisionLabel(identifier: "mug", confidence: 0.80),
            VisionLabel(identifier: "cup", confidence: 0.68),
        ]
        #expect(AttributeEngine.bestLabel(from: labels) == "mug")
    }

    @Test func broadLabelIsLastResort() {
        let onlyBroad = [
            VisionLabel(identifier: "footwear", confidence: 0.9),
            VisionLabel(identifier: "clothing", confidence: 0.8),
        ]
        #expect(AttributeEngine.bestLabel(from: onlyBroad) == "footwear")
        // 具體但信心太低的不能採用
        let weak = onlyBroad + [VisionLabel(identifier: "guitar", confidence: 0.12)]
        #expect(AttributeEngine.bestLabel(from: weak) == "footwear")
        #expect(AttributeEngine.bestLabel(from: []) == nil)
    }

    @Test func sameSeedSameElement() {
        let context = CaptureContext(date: .now, isRaining: nil, isNewPlace: false, isFirstOfLabel: false)
        var a = SeededGenerator(seed: 42)
        var b = SeededGenerator(seed: 42)
        #expect(
            AttributeEngine.element(for: .food, context: context, using: &a)
                == AttributeEngine.element(for: .food, context: context, using: &b)
        )
    }
}

struct RarityEngineTests {
    @Test func thresholds() {
        #expect(Rarity(score: 39) == .common)
        #expect(Rarity(score: 40) == .rare)
        #expect(Rarity(score: 60) == .epic)
        #expect(Rarity(score: 80) == .legendary)
    }

    @Test func contextBonusIsCapped() {
        // 23:00 深夜 + 下雨 + 新地點 + 第一次 = 8 + 6 + 6 + 5 = 25
        let night = Calendar.current.date(bySettingHour: 23, minute: 0, second: 0, of: .now)!
        let context = CaptureContext(date: night, isRaining: true, isNewPlace: true, isFirstOfLabel: true)
        #expect(RarityEngine.contextBonus(context) == 25)
    }

    @Test func aiBonusIsClamped() {
        var rng = SeededGenerator(seed: 1)
        let result = RarityEngine.finalize(preliminary: 50, aiBonus: 99, using: &rng)
        #expect(result.score == 55)
    }

    @Test func statsStayInRange() {
        var rng = SeededGenerator(seed: 7)
        for material in Material.allCases {
            for rarity in Rarity.allCases {
                let stats = StatEngine.stats(material: material, rarity: rarity, using: &rng)
                for value in [stats.hp, stats.attack, stats.defense, stats.speed] {
                    #expect((10...120).contains(value))
                }
            }
        }
    }
}
