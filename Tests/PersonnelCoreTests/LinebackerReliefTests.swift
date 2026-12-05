import XCTest
@testable import PersonnelCore

final class LinebackerReliefTests: XCTestCase {
    func testFreshReserveSpellsTheLoadedLinebackerWithoutChangingTheNumberOfJobs() throws {
        let clubs = Career(seed: 42201).clubs
        let team = try XCTUnwrap(clubs.first(where: { $0.depth(at: .lb).count >= 5 }))
        var equal = team
        let scores = try XCTUnwrap(team.depth(at: .lb).first).skills
        for index in equal.players.indices where equal.players[index].position == .lb {
            equal.players[index].skills = scores
        }
        let roster = try AvailableRoster(equal)
        let backs = try XCTUnwrap(roster.byPosition[.lb])
        for nickel in [false, true] {
            let slots = ScrimmagePersonnel(twoTightEnds: false, nickel: nickel).defenseSlots
            let seats = slots.indices.filter { slots[$0] == .lb }
            XCTAssertTrue(roster.linebackerRelief(for: slots, wear: [:], load: [:]).isEmpty)
            let replacement = roster.linebackerRelief(for: slots, wear: [backs[1].id: 0.85], load: [backs[1].id: 0.95])
            XCTAssertEqual(replacement.count, seats.count)
            XCTAssertEqual(replacement[4]?.id, backs[0].id)
            XCTAssertEqual(replacement[5]?.id, backs[seats.count].id)
            XCTAssertEqual(Set(replacement.values.map(\.id)).count, seats.count)
            let bench = backs.dropFirst(seats.count)
            let tiredBench = Dictionary(uniqueKeysWithValues: bench.map { ($0.id, 0.89) })
                .merging([backs[1].id: 0.85]) { current, _ in current }
            XCTAssertTrue(roster.linebackerRelief(for: slots, wear: tiredBench, load: [backs[1].id: 0.95]).isEmpty)
            var manual = equal
            manual.plan.gmLineup = true
            let gm = try AvailableRoster(manual)
            XCTAssertTrue(gm.linebackerRelief(for: slots, wear: [backs[1].id: 0.85], load: [backs[1].id: 0.95]).isEmpty)
        }
    }
}
