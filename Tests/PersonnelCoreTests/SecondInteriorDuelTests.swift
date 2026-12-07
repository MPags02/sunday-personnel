import XCTest
@testable import PersonnelCore

/// #430: the second defensive tackle's duel with the opposite guard, the center's called help and a protection
/// call that can break down for the whole line.
final class SecondInteriorDuelTests: XCTestCase {
    private func formed(_ left: Bool) throws -> Formation {
        let clubs = Career(seed: 84681).clubs
        return try Formation(attackers: AvailableRoster(clubs[28]), defenders: AvailableRoster(clubs[29]),
                             nickel: true, heavy: false, targetDraw: 0.2, leftEdge: left,
                             offensiveWear: [:], defensiveWear: [:])
    }

    func testTheSecondTackleFacesTheOppositeGuardAndTheCalledCenterSetsAtTheSnap() throws {
        for left in [false, true] {
            let group = try formed(left)
            let second = group.secondInteriorMatchup
            XCTAssertEqual(second.blocker.id, group.offense[left ? 5 : 3].id)
            XCTAssertEqual(second.rusher.id, group.defense[left ? 1 : 2].id)
            // The film read sees the same two men; only the opponent's ratings are the staff's read.
            XCTAssertEqual(group.plannedSecondInteriorMatchup.blocker.id, second.blocker.id)
            XCTAssertEqual(group.plannedSecondInteriorMatchup.protection, second.protection)
            var called = 0, earlier = 0
            for seed in 1...64 {
                var plain = RandomSource(seed: UInt64(seed)), call = RandomSource(seed: UInt64(seed))
                let read = group.lineSupport(for: second, blitz: nil, staffInside: false, mirrored: true, draw: &plain)
                // A called slide always sends the center, whatever the other tackle's split or his scan.
                let sent = try XCTUnwrap(group.lineSupport(for: second, blitz: nil, staffInside: false, mirrored: true,
                                                           called: true, draw: &call))
                called += 1
                XCTAssertEqual(sent.helper.id, group.offense[4].id)
                XCTAssertEqual(sent.oppositeGuard.id, group.offense[left ? 3 : 5].id)
                if let read {
                    XCTAssertLessThan(sent.helpArrival, read.helpArrival)
                    earlier += 1
                }
            }
            XCTAssertEqual(called, 64)
            XCTAssertGreaterThan(earlier, 0)
        }
    }

    func testAHarderLookBreaksTheCallMoreOftenAndSharperReadersLess() {
        let player = Career(seed: 84681).clubs[0].depth(at: .qb)[0]
        func reader(_ awareness: Double) -> Athlete { var p = player; p.skills.awareness = awareness; return p }
        let pivot = 65 + Passing.openingReadingEdge - Passing.calibratedReadingEdge
        let even = Passing.protectionCallMiss(center: reader(pivot), quarterback: reader(pivot), stunt: false, disguise: false, blitz: false)
        XCTAssertEqual(even, 0.35, accuracy: 1e-9)
        XCTAssertGreaterThan(Passing.protectionCallMiss(center: reader(pivot), quarterback: reader(pivot), stunt: true, disguise: true, blitz: true), even)
        XCTAssertLessThan(Passing.protectionCallMiss(center: reader(85), quarterback: reader(85), stunt: false, disguise: false, blitz: false), even)
        // The average opening pair misses an even look as the average pair did in the league the share strength was
        // chosen in (#448), not as a pair of 65 readers.
        let average = 65 + Passing.openingReadingEdge
        XCTAssertEqual(Passing.protectionCallMiss(center: reader(average), quarterback: reader(average), stunt: false, disguise: false, blitz: false),
                       0.35 - Passing.calibratedReadingEdge * 0.012, accuracy: 1e-9)
    }

    func testGamesChartTheSecondTackleAndHeCanGetHomeFirst() throws {
        let league = Career(seed: 64537)
        var charted = 0, led = 0, credited = 0
        var secondRushers = Set<Int>()
        for fixture in league.schedule.prefix(16) {
            var game = try FootballGame(home: league.clubs[fixture.home], away: league.clubs[fixture.away],
                                        seed: 64537 &* 1000 &+ UInt64(fixture.id))
            let record = game.finish()
            for event in record.events {
                guard let pass = event.pass, let second = pass.secondInterior else { continue }
                charted += 1
                secondRushers.insert(second.rusherID)
                XCTAssertTrue(event.offensiveUnit.contains(second.blockerID))
                XCTAssertTrue(event.defensiveUnit.contains(second.rusherID))
                let trailing = try XCTUnwrap(pass.oppositeInterior)
                if pass.secondInteriorLed == true {
                    XCTAssertNotEqual(trailing.rusherID, second.rusherID)
                    if pass.rushLane == .interior, pass.blitz?.arrivedFirst != true {
                        led += 1
                        XCTAssertEqual(event.rusherID, second.rusherID)
                    }
                } else {
                    XCTAssertEqual(trailing.rusherID, second.rusherID)
                }
            }
            credited += secondRushers.reduce(0) { $0 + (record.players[$1]?.film?.rushOpportunities ?? 0) }
        }
        XCTAssertGreaterThan(charted, 300)
        XCTAssertGreaterThan(led, 20)
        XCTAssertGreaterThan(credited, 0)
    }
}
