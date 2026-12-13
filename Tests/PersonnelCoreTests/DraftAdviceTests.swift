import XCTest
@testable import PersonnelCore

/// The staff's draft recommendation weighs position value and the room on the GM's roster, not overall alone (#498).
final class DraftAdviceTests: XCTestCase {
    private static var opened: [UInt64: Career] = [:]

    /// A career one season in, with the GM on the clock for his first selection.
    private func careerOnTheClock(seed: UInt64) throws -> Career {
        if let ready = Self.opened[seed] { return ready }
        var game = Career(seed: seed)
        try game.acceptJob(game.openings[0])
        game.staffOffice?.secureJob = true
        for _ in 1...22 { try game.advanceWeek() }
        try game.openRetention()
        try game.openFreeAgency()
        try game.resolveMarketRound()
        try game.beginDraft()
        Self.opened[seed] = game
        return game
    }

    private func estimate(_ prospect: Prospect, in game: Career, club: Int) -> Int {
        game.prospectEstimate(for: prospect, observer: club, role: prospect.evaluationRole(in: game.clubs[club].plan)).midpoint
    }

    func testCrowdingCountsTheSeatsInTheRoom() {
        // One punter job: a second punter who grades below the first has no seat.
        XCTAssertGreaterThanOrEqual(DraftCapital.crowding(grade: 70, room: [74], at: .p, seats: 1), 8)
        XCTAssertEqual(DraftCapital.crowding(grade: 80, room: [74], at: .p, seats: 1), 0)
        // With no punter at all the room is short, so the pick is worth extra.
        XCTAssertLessThan(DraftCapital.crowding(grade: 70, room: [], at: .p, seats: 1), 0)
        // Four backs: the fifth best has no seat, and the deeper he would sit the more the pick costs.
        let backs = [80, 74, 70, 66]
        let fifth = DraftCapital.crowding(grade: 64, room: backs, at: .rb, seats: 1)
        let buried = DraftCapital.crowding(grade: 58, room: backs, at: .rb, seats: 1)
        XCTAssertGreaterThanOrEqual(fifth, 8)
        XCTAssertGreaterThan(buried, fifth)
        XCTAssertLessThanOrEqual(DraftCapital.crowding(grade: 30, room: backs, at: .rb, seats: 1), 16)
        // Edging out the last back of a full room costs a little; a new starter costs nothing.
        let edges = DraftCapital.crowding(grade: 67, room: backs, at: .rb, seats: 1)
        XCTAssertGreaterThan(edges, 0)
        XCTAssertLessThan(edges, fifth)
        XCTAssertEqual(DraftCapital.crowding(grade: 82, room: backs, at: .rb, seats: 1), 0)
        // A reserve for a room short of its working depth is worth extra, and so is a starter (#596).
        let reserve = DraftCapital.crowding(grade: 60, room: [80, 74], at: .rb, seats: 1)
        XCTAssertLessThan(reserve, 0)
        XCTAssertEqual(DraftCapital.crowding(grade: 84, room: [80, 74], at: .rb, seats: 1), reserve)
        // Taking players out of a room never raises the cost of the same prospect.
        for position in Position.allCases {
            let seats = position.startingJobs
            for grade in stride(from: 50, through: 90, by: 4) {
                var room = (0..<position.rosterSize + 1).map { 86 - $0 * 5 }
                var last = DraftCapital.crowding(grade: grade, room: room, at: position, seats: seats)
                while !room.isEmpty {
                    room.removeLast()
                    let next = DraftCapital.crowding(grade: grade, room: room, at: position, seats: seats)
                    XCTAssertLessThanOrEqual(next, last, "\(position) grade \(grade) with \(room.count) left")
                    last = next
                }
            }
        }
    }

    func testAdviceCoversTheOpenBoardOnceAndTakesNoDraw() throws {
        for seed: UInt64 in [5_117, 88_203] {
            let game = try careerOnTheClock(seed: seed)
            let user = try XCTUnwrap(game.userClub)
            let before = game
            let advice = game.staffDraftAdvice(for: user)
            XCTAssertEqual(game, before)
            XCTAssertEqual(advice, game.staffDraftAdvice(for: user))
            let open = try XCTUnwrap(game.draft).board.filter { $0.teamID == nil }.map(\.id)
            XCTAssertEqual(advice.map(\.id).sorted(), open.sorted())
            XCTAssertEqual(advice.map(\.score), advice.map(\.score).sorted(by: >))
            XCTAssertTrue(advice.allSatisfy { !$0.reason.isEmpty && !$0.reason.contains("\u{2014}") })
        }
    }

    func testAfterTheGMDraftsAPunterTheStaffStopsRecommendingPunters() throws {
        for seed: UInt64 in [5_117, 88_203] {
            var game = try careerOnTheClock(seed: seed)
            let user = try XCTUnwrap(game.userClub)
            let punters = try XCTUnwrap(game.draft).board.filter { $0.teamID == nil && $0.athlete.position == .p }
            // The punter with the best true grade, so the room he joins is known whatever the reports say.
            let chosen = try XCTUnwrap(punters.max { ($0.athlete.grade, $1.id) < ($1.athlete.grade, $0.id) })
            let earlier = Dictionary(uniqueKeysWithValues: game.staffDraftAdvice(for: user).map { ($0.id, $0.score) })
            try game.chooseProspect(chosen.id)
            guard game.market?.phase == .draft, game.draft?.onClock?.owner == user else { continue }
            let advice = game.staffDraftAdvice(for: user)
            let rank = Dictionary(uniqueKeysWithValues: advice.enumerated().map { ($1.id, $0) })
            let left = try XCTUnwrap(game.draft).board.filter { $0.teamID == nil && $0.athlete.position == .p }
            XCTAssertFalse(left.isEmpty)
            for punter in left where estimate(punter, in: game, club: user) <= chosen.athlete.grade {
                let line = try XCTUnwrap(advice.first { $0.id == punter.id })
                XCTAssertTrue(line.reason.hasPrefix("No room at P"), "seed \(seed): \(line.reason)")
                XCTAssertLessThan(line.score, try XCTUnwrap(earlier[punter.id]), "seed \(seed)")
                XCTAssertGreaterThanOrEqual(try XCTUnwrap(rank[punter.id]), 32, "seed \(seed)")
            }
            XCTAssertNotEqual(game.draft?.board.first { $0.id == advice[0].id }?.athlete.position, .p)
        }
    }

    func testAFullRoomOfBetterBacksKeepsABackOffTheTopOfTheBoard() throws {
        for seed: UInt64 in [5_117, 88_203] {
            let game = try careerOnTheClock(seed: seed)
            let user = try XCTUnwrap(game.userClub)
            let open = try XCTUnwrap(game.draft).board.filter { $0.teamID == nil }
            for position in [Position.rb, .wr, .lb] {
                // Stock the room with the league's best at the position, enough to fill every seat.
                var crowded = game
                let stars = game.clubs.filter { $0.id != user }.flatMap(\.players).filter { $0.position == position }
                    .sorted { ($0.grade, $1.id) > ($1.grade, $0.id) }.prefix(position.rosterSize)
                crowded.clubs[user].players.removeAll { $0.position == position }
                for (offset, star) in stars.enumerated() {
                    var copy = star
                    copy.id = 9_000_000 + offset
                    crowded.clubs[user].players.append(copy)
                }
                let worst = try XCTUnwrap(stars.last).grade
                let base = Dictionary(uniqueKeysWithValues: game.staffDraftAdvice(for: user).map { ($0.id, $0) })
                let advice = crowded.staffDraftAdvice(for: user)
                let blocked = open.filter { $0.athlete.position == position && estimate($0, in: game, club: user) <= worst }
                XCTAssertFalse(blocked.isEmpty)
                for prospect in blocked {
                    let line = try XCTUnwrap(advice.first { $0.id == prospect.id })
                    XCTAssertTrue(line.reason.hasPrefix("No room"), "seed \(seed) \(position): \(line.reason)")
                    // A prospect who had a seat before the room filled is worth clearly less now.
                    let before = try XCTUnwrap(base[prospect.id])
                    if !before.reason.hasPrefix("No room") {
                        XCTAssertLessThan(line.score, before.score - 2, "seed \(seed) \(position)")
                    }
                }
                let top = try XCTUnwrap(open.first { $0.id == advice[0].id })
                XCTAssertFalse(blocked.contains { $0.id == top.id }, "seed \(seed) \(position)")
            }
        }
    }

    func testAnEmptyRoomMakesTheBestProspectThereAStarter() throws {
        var thin = 0
        for seed: UInt64 in 5_117...5_119 {
            let game = try careerOnTheClock(seed: seed)
            let user = try XCTUnwrap(game.userClub)
            var empty = game
            empty.clubs[user].players.removeAll { $0.position == .cb }
            let cornerbacks = Set(try XCTUnwrap(game.draft).board.filter { $0.teamID == nil && $0.athlete.position == .cb }.map(\.id))
            let base = Dictionary(uniqueKeysWithValues: game.staffDraftAdvice(for: user).map { ($0.id, $0) })
            let advice = empty.staffDraftAdvice(for: user).filter { cornerbacks.contains($0.id) }
            XCTAssertTrue(advice.allSatisfy { $0.reason == "Fills an open starting job at CB" }, "seed \(seed)")
            // Every corner is worth at least as much with every job open, the reserve for a thin room included.
            for line in advice {
                let before = try XCTUnwrap(base[line.id])
                XCTAssertGreaterThanOrEqual(line.score, before.score, "seed \(seed): \(before.reason)")
                if before.reason.hasPrefix("Adds depth") { thin += 1 }
            }
        }
        XCTAssertGreaterThan(thin, 0)
    }

    func testAdviceLeavesRivalSelectionsUnchanged() throws {
        var asked = try careerOnTheClock(seed: 88_203)
        var silent = asked
        let user = try XCTUnwrap(asked.userClub)
        _ = asked.staffDraftAdvice(for: user)
        let open = try XCTUnwrap(asked.draft).board.filter { $0.teamID == nil }
        let choice = try XCTUnwrap(open.min { ($0.publicRank ?? Int.max, $0.id) < ($1.publicRank ?? Int.max, $1.id) }).id
        try asked.chooseProspect(choice)
        try silent.chooseProspect(choice)
        _ = asked.staffDraftAdvice(for: user)
        XCTAssertEqual(asked, silent)
    }
}
