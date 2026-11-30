import XCTest
@testable import PersonnelCore

final class DraftCapitalTests: XCTestCase {
    func testQuarterbackReserveOpportunityRewardsARealOpeningAndStillAllowsASecondProspect() {
        let prospect = ScoutingEstimate(midpoint: 72, uncertainty: 6)
        XCTAssertEqual(DraftCapital.quarterbackReserveCompetition(prospect, rankedRoom: []), 0)
        XCTAssertEqual(DraftCapital.quarterbackReserveCompetition(prospect, rankedRoom: [90]), 0)
        XCTAssertEqual(DraftCapital.quarterbackReserveCompetition(prospect, rankedRoom: [90, 64, 60]), 0)
        let contender = DraftCapital.quarterbackReserveCompetition(prospect, rankedRoom: [90, 72])
        let thirdJobContested = DraftCapital.quarterbackReserveCompetition(prospect, rankedRoom: [90, 72, 70])
        let blocked = DraftCapital.quarterbackReserveCompetition(prospect, rankedRoom: [90, 83, 76])
        XCTAssertGreaterThan(contender, 0)
        XCTAssertGreaterThan(thirdJobContested, contender)
        XCTAssertGreaterThan(blocked, thirdJobContested)
        let successor = ScoutingEstimate(midpoint: 90, uncertainty: 5)
        XCTAssertEqual(DraftCapital.quarterbackReserveCompetition(successor, rankedRoom: [93, 83, 76]), 0)
        let expiring = DraftCapital.incumbent(grade: 80, age: 38, control: 1, at: .qb)
        XCTAssertLessThan(DraftCapital.quarterbackReserveCompetition(prospect, rankedRoom: [90, expiring]),
                          DraftCapital.quarterbackReserveCompetition(prospect, rankedRoom: [90, 80]))
    }

    func testQuarterbackChosenMinutesAgoKeepsTheDraftRoomsOwnReportUntilCamp() throws {
        var game = Career(seed: 92_867)
        try game.acceptJob(game.openings[0])
        let club = try XCTUnwrap(game.clubs.first { $0.id != game.userClub })
        let role = PlayerRole.preferred(at: .qb, in: club.plan)
        let scout = game.staffMember(.scouting, club: club.id)
        var rookie = try XCTUnwrap(game.draft?.board.first { prospect in
            prospect.athlete.position == .qb && prospect.rivalDraftGrade(for: role, club: club.id, scout: scout)
                != Evaluation.grade(prospect.athlete, observer: club.id, scoutQuality: scout?.evaluation ?? 65)
        })
        rookie.teamID = club.id
        let draftGrade = rookie.rivalDraftGrade(for: role, club: club.id, scout: scout)
        XCTAssertEqual(game.draftQuarterbackRoom(on: [rookie.athlete], for: club, selected: [rookie], scout: scout), [])
        game.market?.contracts[rookie.id] = try Deal(annual: 1_000, years: 4, guaranteed: 2_000, shape: .even)
        XCTAssertEqual(game.draftQuarterbackRoom(on: [rookie.athlete], for: club, selected: [rookie], scout: scout), [draftGrade])
        XCTAssertNotEqual(game.draftQuarterbackRoom(on: [rookie.athlete], for: club, selected: [], scout: scout), [draftGrade])
    }

    func testAllPositionsRewardBetterPlayersAndDistinguishAlternatives() {
        for pos in Position.allCases {
            XCTAssertGreaterThan(DraftCapital.talent(90, at: pos), DraftCapital.talent(75, at: pos))
            XCTAssertGreaterThan(DraftCapital.scarcity(grade: 82, alternative: 58),
                                 DraftCapital.scarcity(grade: 82, alternative: 84))
            let vacancy = DraftCapital.competition(grade: 75, at: pos, seats: pos.startingJobs, incumbent: 43, veteran: nil)
            let ready = DraftCapital.competition(grade: 75, at: pos, seats: pos.startingJobs, incumbent: 88, veteran: nil)
            let market = DraftCapital.competition(grade: 75, at: pos, seats: pos.startingJobs, incumbent: 43, veteran: 82)
            XCTAssertGreaterThan(vacancy, market)
            XCTAssertGreaterThan(market, ready)
        }
        let secure = DraftCapital.incumbent(grade: 78, age: 25, control: 4, at: .p)
        let bridge = DraftCapital.incumbent(grade: 78, age: 38, control: 1, at: .p)
        XCTAssertGreaterThan(secure, bridge)
        XCTAssertGreaterThan(DraftCapital.incumbent(grade: 78, age: 34, control: 2, at: .p),
                             DraftCapital.incumbent(grade: 78, age: 34, control: 2, at: .rb))
        XCTAssertGreaterThan(DraftCapital.talent(85, at: .ot), DraftCapital.talent(95, at: .p))
        XCTAssertGreaterThan(DraftCapital.talent(99, at: .p), DraftCapital.talent(60, at: .ot))
    }

    func testTwoElitePuntersDoNotDisplaceEightStrongEveryDownProspects() throws {
        var game = Career(seed: 33_801)
        let user = game.openings[0]
        try game.acceptJob(user)
        var board = try XCTUnwrap(game.draft)
        let positions: [Position] = [.ot, .wr, .edge, .cb, .dt]
        var room = Array(board.board.filter { positions.contains($0.athlete.position) }.prefix(16))
        let punters = Array(board.board.filter { $0.athlete.position == .p }.prefix(2))
        XCTAssertEqual(punters.count, 2)
        room.append(contentsOf: punters)
        for index in room.indices {
            let grade = room[index].athlete.position == .p ? (room[index].id == punters[0].id ? 99.0 : 93.0) : 87.0
            room[index].athlete.skills = Skills(power: grade, speed: grade, technique: grade, awareness: grade, hands: grade, stamina: grade)
            room[index].collegeAssignments = nil
        }
        board.board = room
        board.rankPublicBoard()
        XCTAssertTrue(board.board.filter { $0.athlete.position == .p }.allSatisfy { ($0.publicRank ?? 0) > 8 })
        let rivals = Array(game.clubs.indices.filter { $0 != user }.prefix(8))
        board.order = (rivals + [user]).map { PickRight(year: board.year, round: 1, original: $0, owner: $0) }
        game.draft = board
        game.market?.phase = .draft
        try game.advanceDraft()
        let first = try XCTUnwrap(game.draft?.selected)
        XCTAssertEqual(first.count, 8)
        XCTAssertTrue(first.allSatisfy { $0.athlete.position != .p })
    }

    func testPublicBoardMigrationRetainsScoutingAndHistoricalRanks() throws {
        var game = Career(seed: 33_801)
        try game.acceptJob(game.openings[0])
        let id = try XCTUnwrap(game.draft?.board.first { $0.athlete.position == .p }?.id)
        try game.scout(id, method: .workout)
        game.pinProspect(id)
        let observed = try XCTUnwrap(game.draft?.board.first { $0.id == id })
        let initial = try XCTUnwrap(observed.publicRank)
        let index = try XCTUnwrap(game.draft?.board.firstIndex { $0.id == id })
        var legacy = game
        legacy.draft?.board[index].publicRank = 1
        legacy.draft?.ranksByDraftCapital = nil
        var active = legacy
        active.draft?.cursor = 1
        active.restorePublicDraftBoard()
        XCTAssertEqual(active.draft?.board[index].publicRank, 1)
        legacy.restorePublicDraftBoard()
        XCTAssertEqual(legacy.draft?.board[index].publicRank, initial)
        XCTAssertEqual(legacy.draft?.board[index].visits, observed.visits)
        XCTAssertEqual(legacy.draft?.board[index].pinned, true)
        XCTAssertEqual(legacy.draft?.ranksByDraftCapital, true)
        XCTAssertEqual(legacy, game)
    }

    func testGeneralManagerCanTakeAPunterWithFirstOverallPick() throws {
        var game = Career(seed: 33801)
        let club = game.openings[0]
        try game.acceptJob(club)
        game.market?.phase = .draft
        let candidate = try XCTUnwrap(game.draft?.board.filter { $0.athlete.position == .p }.last)
        XCTAssertGreaterThan(candidate.publicRank ?? 0, 32)
        game.draft?.order = [PickRight(year: 2027, round: 1, original: club, owner: club)]
        try game.chooseProspect(candidate.id, rationale: "Field position")
        let chosen = try XCTUnwrap(game.draft?.selected.first)
        XCTAssertEqual(chosen.id, candidate.id)
        XCTAssertEqual(chosen.draftSlot, 1)
        XCTAssertEqual(chosen.teamID, club)
        XCTAssertEqual(chosen.selectionRationale, "Field position")
        XCTAssertEqual(game.market?.contracts[chosen.id]?.originalAnnual, RookieScale.annual(slot: 1))
    }
}
