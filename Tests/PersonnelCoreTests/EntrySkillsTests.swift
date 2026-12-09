import XCTest
@testable import PersonnelCore

/// A young player arrives close to his final speed and strength and raw in what is learned, so a league
/// keeps its athleticism as its classes grow up (#330).
final class EntrySkillsTests: XCTestCase {
    func testWhatAYoungPlayerHasToLearnAddsUpToHisEntryGap() {
        for position in Position.allCases {
            for age in [20, 22, 25] {
                let prime = 78.0
                let unlearned = PlayerCeiling.unlearned(prime: prime, age: age, position: position)
                XCTAssertEqual(unlearned.grade(at: position),
                               prime - PlayerCeiling.entryLevel(prime: prime, age: age, position: position), accuracy: 0.001)
            }
        }
    }

    func testSpeedIsNearlyThereAndTechniqueIsNot() {
        let unlearned = PlayerCeiling.unlearned(prime: 78, age: 21, position: .rb)
        XCTAssertGreaterThan(unlearned.speed, 0)
        XCTAssertLessThan(unlearned.speed, unlearned.power)
        XCTAssertLessThan(unlearned.power, unlearned.technique)
        XCTAssertLessThan(unlearned.speed * 3, unlearned.technique)
        XCTAssertEqual(unlearned.technique, unlearned.awareness, accuracy: 0.001)
    }

    func testAPlayerPastHisLearningYearsHasNothingLeftToLearn() {
        for position in Position.allCases {
            let unlearned = PlayerCeiling.unlearned(prime: 78, age: PlayerCeiling.declineAge(position), position: position)
            XCTAssertEqual(unlearned.grade(at: position), 0)
            XCTAssertEqual(unlearned.speed, 0)
        }
    }

    func testAClassArrivesFasterThanItIsPolished() throws {
        var youngGap = 0.0, young = 0.0, olderGap = 0.0, older = 0.0
        for seed: UInt64 in [33001, 33002, 33003] {
            let board = try XCTUnwrap(Career(seed: seed).draft?.board)
            // Linemen carry their own speed offset, so compare the positions that do not.
            for prospect in board.map(\.athlete) where prospect.position.typicalSpeedAdjustment == 0 && ![.k, .p].contains(prospect.position) {
                let gap = prospect.skills.speed - (prospect.skills.technique + prospect.skills.awareness) / 2
                if prospect.age <= 21 { youngGap += gap; young += 1 } else if prospect.age >= 24 { olderGap += gap; older += 1 }
            }
        }
        XCTAssertGreaterThan(young, 60)
        XCTAssertGreaterThan(older, 30)
        XCTAssertGreaterThan(youngGap / young, 4, "A 21 year old is faster than he is polished")
        XCTAssertGreaterThan(youngGap / young, olderGap / older + 1.5, "The gap closes as the learning years run out")
    }

    func testAStarterGrowsIntoHisTechniqueWithoutHavingLostHisSpeed() throws {
        let game = Career(seed: 33004)
        let board = try XCTUnwrap(game.draft?.board)
        let young = board.map(\.athlete).filter { $0.age <= 22 && [.rb, .wr, .cb, .s, .lb].contains($0.position) }
        XCTAssertGreaterThan(young.count, 30)
        var work = PlayerLine()
        work.snaps = 1_000
        var speed = 0.0, technique = 0.0
        for prospect in young {
            var player = prospect, random = RandomSource(seed: 3_300 &+ UInt64(prospect.id))
            while player.age < 26 {
                DevelopmentWork.train(&player, season: work, local: work, plan: game.clubs[0].plan, coach: nil,
                                      shareAway: 0, recovering: false, random: &random)
                player.age += 1
            }
            speed += player.skills.speed - prospect.skills.speed
            technique += player.skills.technique - prospect.skills.technique
        }
        XCTAssertGreaterThanOrEqual(speed / Double(young.count), 0)
        XCTAssertGreaterThan(technique / Double(young.count), speed / Double(young.count) + 3)
    }
}
