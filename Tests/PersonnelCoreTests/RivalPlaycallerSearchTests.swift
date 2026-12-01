import XCTest
@testable import PersonnelCore

final class RivalPlaycallerSearchTests: XCTestCase {
    private func returningDefenders(_ career: inout Career, club: Int) throws -> [Int] {
        let starters = [Position.edge, .dt, .lb, .cb, .s].flatMap { career.clubs[club].depth(at: $0).prefix(2) }.prefix(6)
        var lines: [Int: PlayerLine] = [:]
        for player in starters {
            var line = PlayerLine()
            line.snaps = 535
            line.schemeSnaps = [Coverage.quarters.playedFilmKey: line.snaps]
            lines[player.id] = line
            career.statistics[player.id] = line
            career.market!.contracts[player.id] = try Deal(annual: 1_000, years: 2, guaranteed: 0, shape: .even)
        }
        career.teamStatistics = [club: lines]
        return starters.map(\.id)
    }

    func testMatchingReturningPlayersAndBetterCoordinatorSkillsCanEarnARealPremium() throws {
        var game = Career(seed: 84217)
        let club = 25
        var office = try XCTUnwrap(game.staffOffice)
        var departing = try XCTUnwrap(office.staffs[club].first { $0.role == .defense })
        departing.defense = .quarters
        var low = office.candidates.first { $0.role == .defense }!
        var mentor = office.candidates.last { $0.role == .defense }!
        low.teaching = 53; low.adaptation = 49; low.evaluation = 70; low.defense = .press
        mentor.teaching = 86; mentor.adaptation = 73; mentor.evaluation = 61; mentor.defense = .quarters
        office.candidates = [low, mentor]
        let fixed = office.payroll(at: club) - departing.salary
        office.budgets[club] = fixed + mentor.salary
        try game.acceptJob(game.openings[0])
        let players = try returningDefenders(&game, club: club)
        func choice() -> Int? { game.rivalPlaycaller(for: departing, at: club, office: office)?.id }
        XCTAssertEqual(choice(), mentor.id)
        office.budgets[club] -= 1
        XCTAssertEqual(choice(), low.id)
        office.budgets[club] = fixed + low.salary - 1
        XCTAssertNil(choice())
        office.budgets[club] = fixed + 4_000
        // Five of eleven returning starters cannot establish that the unit knows this plan.
        let sixth = players[5]
        game.market!.contracts[sixth] = try Deal(annual: 1_000, years: 1, guaranteed: 0, shape: .even)
        XCTAssertEqual(choice(), low.id)
        game.market!.extensions[sixth] = try Deal(annual: 1_000, years: 1, guaranteed: 0, shape: .even)
        XCTAssertEqual(choice(), mentor.id)
        for id in players { game.statistics[id]?.schemeSnaps = nil }
        XCTAssertEqual(choice(), low.id)
        game.statistics[sixth]?.schemeSnaps = [Coverage.quarters.playedFilmKey: 1]
        XCTAssertEqual(choice(), low.id)
        for id in players { game.statistics[id]?.schemeSnaps = [Coverage.quarters.playedFilmKey: 535] }
        low.defense = .quarters
        office.candidates = [low, mentor]
        XCTAssertEqual(choice(), low.id)
        low.defense = .press
        office.candidates = [low, mentor]
        XCTAssertEqual(choice(), mentor.id)
        mentor.evaluation = 92
        office.candidates = [low, mentor]
        XCTAssertEqual(choice(), low.id)
    }

    func testAConfirmedReturningCoordinatorCompetesAtRolePayAndIsRemovedFromBothMarkets() throws {
        var game = Career(seed: 72843)
        try game.acceptJob(game.openings[0])
        let club = 25
        var office = try XCTUnwrap(game.staffOffice)
        var departing = try XCTUnwrap(office.staffs[club].first { $0.role == .defense })
        departing.defense = .quarters
        var outside = office.candidates.first { $0.role == .defense }!
        outside.teaching = 58; outside.adaptation = 51; outside.evaluation = 76
        var former = office.candidates.first { $0.role == .head }!
        former.teaching = 86; former.adaptation = 79; former.evaluation = 60
        former.coordinatorService = [club: .defense]
        former.defense = .quarters
        outside.defense = .press
        _ = try returningDefenders(&game, club: club)
        office.candidates = [outside, former]
        let cost = former.salary(as: .defense)
        office.budgets[club] = office.payroll(at: club) - departing.salary + cost
        let other = (club + 1) % game.clubs.count
        office.budgets[other] = 50_000
        let recommendation = game.rivalPlaycaller(for: departing, at: club, office: office)
        XCTAssertEqual(recommendation?.id, former.id)
        let manual = try XCTUnwrap(office.appointment(.promotion(departing.id, from: club), at: other, year: game.year))
        XCTAssertEqual(manual.replacement?.id, outside.id)
        XCTAssertTrue(office.promote(departing.id, from: club, to: other, year: game.year, replacementID: recommendation?.id))
        XCTAssertEqual(office.staffs[club].first { $0.role == .defense }?.salary, cost)
        XCTAssertFalse(office.candidates.contains { $0.id == former.id })
        XCTAssertEqual(office.staffs.flatMap { $0 }.filter { $0.id == former.id }.count, 1)
        XCTAssertEqual(office.staffs[other].first { $0.role == .head }?.id, departing.id)
    }

    func testSubordinateAndUnwillingCandidatesRemainOutsideTheSearch() throws {
        let game = Career(seed: 51671)
        let club = 3
        var office = try XCTUnwrap(game.staffOffice)
        let index = try XCTUnwrap(office.staffs[club].firstIndex { $0.role == .head })
        office.staffs[club][index].callsOffense = true
        let OC = try XCTUnwrap(office.staffs[club].first { $0.role == .offense })
        XCTAssertNil(game.rivalPlaycaller(for: OC, at: club, office: office))
        office.staffs[club][index].callsOffense = false
        var wrong = try XCTUnwrap(office.candidates.first { $0.role == .head })
        wrong.coordinatorService = [club: .defense, club + 1: .offense]
        office.candidates = [wrong]
        XCTAssertNil(game.rivalPlaycaller(for: OC, at: club, office: office))
    }
}
