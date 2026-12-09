import XCTest
@testable import PersonnelCore

/// Rival draft rooms count the seats in a position room and the rookies they have already taken there (#568).
final class RivalDraftCrowdingTests: XCTestCase {
    func testEachMorePickAtAPositionInOneClassCostsMore() {
        for position in Position.allCases {
            XCTAssertEqual(DraftCapital.classCrowding(taken: 0, at: position), 0)
            let second = DraftCapital.classCrowding(taken: 1, at: position)
            let third = DraftCapital.classCrowding(taken: 2, at: position)
            let fourth = DraftCapital.classCrowding(taken: 3, at: position)
            XCTAssertGreaterThan(second, 0)
            // The step up grows each time: a third costs more over a second than a second did over a first.
            XCTAssertGreaterThan(third - second, second)
            XCTAssertGreaterThan(fourth - third, third - second)
        }
        // Rooms with fewer reserve seats fill sooner, and only one quarterback takes the practice snaps.
        XCTAssertGreaterThan(DraftCapital.classCrowding(taken: 1, at: .c), DraftCapital.classCrowding(taken: 1, at: .lb))
        XCTAssertGreaterThan(DraftCapital.classCrowding(taken: 1, at: .qb), DraftCapital.classCrowding(taken: 1, at: .te))
    }

    func testRivalsSpreadADraftClassAcrossPositionsAndPickTheSameWayEachTime() throws {
        var stacks = 0, drafts = 0
        for seed: UInt64 in [5_117, 88_203, 41_090] {
            var game = Career(seed: seed)
            try game.acceptJob(game.openings[0])
            game.staffOffice?.secureJob = true
            for _ in 1...22 { try game.advanceWeek() }
            try game.openRetention()
            try game.openFreeAgency()
            try game.resolveMarketRound()
            try game.beginDraft()
            let user = try XCTUnwrap(game.userClub)
            func finish(_ start: Career) throws -> Career {
                var game = start
                while game.market?.phase == .draft {
                    let pick = try XCTUnwrap(game.staffDraftAdvice(for: user).first)
                    try game.chooseProspect(pick.id)
                }
                return game
            }
            let done = try finish(game)
            // No new draw decides a pick: the same career drafts the same class and ends in the same random state.
            XCTAssertEqual(try finish(game), done, "seed \(seed)")

            let picked = try XCTUnwrap(done.draft).board.filter { $0.draftSlot != nil && $0.teamID != nil && $0.teamID != user }
            let counts = Dictionary(grouping: picked, by: { "\($0.teamID!) \($0.athlete.position.rawValue)" }).mapValues(\.count)
            drafts += 1
            stacks += counts.values.filter { $0 >= 3 }.count
            XCTAssertLessThanOrEqual(counts.values.max() ?? 0, 4, "seed \(seed): \(counts.filter { $0.value > 4 })")
            let quarterbacks = counts.filter { $0.key.hasSuffix(" QB") }
            XCTAssertLessThanOrEqual(quarterbacks.values.max() ?? 0, 2, "seed \(seed)")
            // The class still covers the field: every position group is drafted.
            XCTAssertGreaterThanOrEqual(Set(picked.map(\.athlete.position)).count, 12, "seed \(seed)")
        }
        // Before the change about 19 club-positions a draft held three or more picks. The NFL has a handful.
        XCTAssertLessThanOrEqual(stacks, 4 * drafts)
    }
}
