import XCTest
@testable import PersonnelCore

final class SecondaryRunContactTests: XCTestCase {
    func testFitterAndSupportRaceToTheSameRunnerWithTheBoxSafetyAccountedFor() throws {
        let clubs = Career(seed: 10862).clubs
        let group = Formation(attackers: try AvailableRoster(clubs[19]), defenders: try AvailableRoster(clubs[3]),
                              nickel: true, heavy: false, targetDraw: 0.4, leftEdge: true,
                              offensiveWear: [:], defensiveWear: [:])
        var arrived = Set<Int>()
        var earlierBoxWins = 0
        for repetition in 0..<600 {
            let seed = UInt64(repetition) &* 0xf5444e364e7abf49
            var random = RandomSource(seed: seed)
            let track: RunFitArrival.Track = repetition.isMultiple(of: 2) ? .outside : .inside
            let fit = RunFitArrival(in: group, track: track, space: 0.8, safetyDown: true,
                                    scraping: nil, draw: &random)
            func reach(_ depth: Double) -> SupportRunContact? {
                fit.secondaryContact(in: group, before: depth, shell: .quarters, safetyDown: true,
                                     pressed: true, seed: seed)
            }
            XCTAssertNil(reach(0.5))
            let short = reach(3.5), deep = reach(7)
            if let short {
                XCTAssertEqual(deep?.player.id, short.player.id)
                XCTAssertEqual(deep?.depth, short.depth)
            } else if deep != nil {
                earlierBoxWins += 1
            }
            if let deep {
                XCTAssertTrue(group.defense[6...10].contains { $0.id == deep.player.id })
                XCTAssertNotEqual(group.defense[9].id, deep.player.id)
                XCTAssertNotEqual(fit.defender.id, deep.player.id)
                XCTAssertLessThan(deep.depth, 7)
                arrived.insert(deep.player.id)
            }
        }
        XCTAssertGreaterThan(arrived.count, 1)
        XCTAssertGreaterThan(earlierBoxWins, 0)
    }

    func testGoalLineSupportClosesBeforeTheBallCanScore() throws {
        let clubs = Career(seed: 10862).clubs
        let group = Formation(attackers: try AvailableRoster(clubs[19]), defenders: try AvailableRoster(clubs[3]),
                              nickel: true, heavy: false, targetDraw: 0.4, leftEdge: true,
                              offensiveWear: [:], defensiveWear: [:])
        var earlierContact = 0
        var assistedBeforeGoal = 0
        for repetition in 0..<600 {
            let seed = UInt64(repetition) &* 0xf5444e364e7abf49
            var random = RandomSource(seed: seed)
            let fit = RunFitArrival(in: group, track: .inside, space: 0.8, safetyDown: false,
                                    scraping: nil, draw: &random)
            let ordinary = fit.secondaryContact(in: group, before: 8, shell: .quarters,
                                                 safetyDown: false, pressed: true, seed: seed)
            if let contact = fit.secondaryContact(in: group, before: 8, shell: .quarters,
                                                   safetyDown: false, pressed: true, seed: seed, goalLine: 5) {
                XCTAssertLessThan(contact.depth, 5)
                XCTAssertNotEqual(contact.player.id, fit.defender.id)
                if contact.depth < (ordinary?.depth ?? .infinity) { earlierContact += 1 }
            }
            let stopped = fit.closingSupport(in: group, at: 2.5, soloTravel: 4, shell: .quarters,
                                             safetyDown: false, pressed: true, tired: 0, seed: seed, goalLine: 5)
            if let stopped {
                XCTAssertNotEqual(stopped.player.id, fit.defender.id)
                XCTAssertLessThan(stopped.depth, 6.5)
                assistedBeforeGoal += 1
            }
            XCTAssertNil(fit.closingSupport(in: group, at: 5, soloTravel: 4, shell: .quarters,
                                            safetyDown: false, pressed: true, tired: 0, seed: seed, goalLine: 5))
        }
        XCTAssertGreaterThan(earlierContact, 0)
        XCTAssertGreaterThan(assistedBeforeGoal, 0)
    }

    func testReceiverStalkAndSafetyReadChangeWhichActualDefendersCanGetThere() throws {
        let clubs = Career(seed: 10862).clubs
        let offense = try AvailableRoster(clubs[19])
        func formation(receiverBlock: Double, safetyRead: Double) throws -> Formation {
            var defense = clubs[3]
            for i in defense.players.indices where defense.players[i].position == .s {
                defense.players[i].skills.awareness = safetyRead
                defense.players[i].skills.speed = safetyRead
            }
            var unit = offense.offensiveUnit(twoEnds: false, wear: [:])
            for i in 7...9 {
                unit[i].skills.power = receiverBlock
                unit[i].skills.technique = receiverBlock
            }
            return Formation(attackers: offense, defenders: try AvailableRoster(defense), nickel: true, heavy: false,
                             targetDraw: 0.4, leftEdge: true, offensiveWear: [:], defensiveWear: [:], selectedOffense: unit)
        }
        func arrivals(_ group: Formation) -> [Position: Int] {
            var found = [Position: Int]()
            for repetition in 0..<1_000 {
                let seed = UInt64(repetition) &* 0xf5444e364e7abf49
                var random = RandomSource(seed: seed)
                let fit = RunFitArrival(in: group, track: .outside, space: 0.8, safetyDown: false,
                                        scraping: nil, draw: &random)
                if let spot = fit.secondaryContact(in: group, before: 6, shell: .quarters,
                                                   safetyDown: false, pressed: true, seed: seed) {
                    found[spot.player.position, default: 0] += 1
                }
            }
            return found
        }
        let slow = try arrivals(formation(receiverBlock: 65, safetyRead: 45))
        let fast = try arrivals(formation(receiverBlock: 65, safetyRead: 92))
        XCTAssertGreaterThan(fast[.s, default: 0], slow[.s, default: 0])
        let free = try arrivals(formation(receiverBlock: 40, safetyRead: 65))
        let stalked = try arrivals(formation(receiverBlock: 93, safetyRead: 65))
        XCTAssertGreaterThan(free[.cb, default: 0], stalked[.cb, default: 0])
    }
}
