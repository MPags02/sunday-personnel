import XCTest
@testable import PersonnelCore

final class ReturnJobValueTests: XCTestCase {
    private func measured(_ attempts: Int, yards: Int, lost: Int = 0, kick: Bool = false) -> PlayerLine {
        var film = PlayerLine(), split = ReturnBreakdown()
        let line = ReturnLine(attempts: attempts, yards: yards, touchdowns: 0)
        if kick { split.kickoffs = line } else { split.punts = line }
        film.returnBreakdown = split
        film.returns = attempts
        film.returnYards = yards
        if lost > 0 { film.puntMuffs = PuntMuffLine(fumbles: lost, lost: lost) }
        return film
    }

    private func example() -> (team: GameClub, returner: Athlete, incumbent: Athlete) {
        var team = Career(seed: 111_428).clubs[16]
        for i in team.players.indices {
            let score = 50.0
            team.players[i].skills = Skills(power: score, speed: score, technique: score, awareness: score, hands: score, stamina: score)
            team.players[i].weeksOut = 0
        }
        let receivers = team.players.indices.filter { team.players[$0].position == .wr }
        let next = receivers[3], target = receivers[4]
        team.players[next].skills = Skills(power: 82, speed: 82, technique: 82, awareness: 82, hands: 82, stamina: 82)
        team.players[target].skills = Skills(power: 91, speed: 91, technique: 91, awareness: 91, hands: 91, stamina: 91)
        let incumbent = team.players[next]
        let targetPlayer = team.players.remove(at: target)
        return (team, targetPlayer, incumbent)
    }

    func testSpecificReturnAssignmentComparesWithRealIncumbentAndLeavesReceiverGradeAlone() throws {
        let (club, player, incumbent) = example(), film = measured(26, yards: 416)
        var career = Career(seed: 111_428)
        career.prepareManagement()
        career.clubs[club.id] = club
        career.clubs[club.id].players.append(player)
        career.market?.lastSeason[player.id] = film
        career.market?.lastSeason[incumbent.id] = measured(30, yards: 90)
        let good = career.evaluation(of: player, for: club.id)
        career.market?.lastSeason[player.id] = measured(26, yards: 65)
        let poor = career.evaluation(of: player, for: club.id)
        XCTAssertEqual(good.projectedGrade, poor.projectedGrade)
        XCTAssertEqual(good.expectedRole, poor.expectedRole)
        XCTAssertEqual(good.receiving, poor.receiving)
        XCTAssertEqual(good.job, poor.job)
        XCTAssertEqual(good.returnJob?.label, "PR")
        XCTAssertGreaterThan(good.estimate, poor.estimate)
        XCTAssertNil(poor.returnJob)
        XCTAssertTrue(good.roleIncludingReturns.hasSuffix(" + PR"))
        XCTAssertEqual(poor.roleIncludingReturns, poor.job)
        career.market?.lastSeason[player.id] = film
        career.market?.lastSeason[incumbent.id] = measured(35, yards: 665)
        XCTAssertLessThan(career.evaluation(of: player, for: club.id).estimate, good.estimate)
    }

    /// These examples place a projected arrival with the club's read of players it has no film on.
    private func noFilm(_ club: GameClub) -> (Athlete) -> Int { { Evaluation.grade($0, observer: club.id) } }

    func testSmallUnclassifiedAndInterceptionSamplesDoNotPriceAJob() {
        let (club, player, _) = example()
        var legacy = PlayerLine()
        legacy.returns = 40
        legacy.returnYards = 990
        var picks = ReturnBreakdown()
        picks.interceptions = ReturnLine(attempts: 8, yards: 412, touchdowns: 4)
        var other = legacy
        other.returnBreakdown = picks
        for sample in [measured(1, yards: 96), legacy, other] {
            XCTAssertNil(ReturnJobValue.assess(player, club: club, film: sample, weeks: 18, filmFor: { _ in PlayerLine() }, read: noFilm(club)))
        }
    }

    func testActualAvailableJobControlsDurationAndLostMuffsLowerOnlyPuntValue() throws {
        var (club, player, incumbent) = example()
        club.players.append(player)
        func job(_ roster: GameClub, _ film: PlayerLine) -> ReturnJobValue? {
            ReturnJobValue.assess(player, club: roster, film: film, weeks: 18, filmFor: { _ in self.measured(20, yards: 200) }, read: noFilm(roster))
        }
        let punt = measured(20, yards: 360)
        let whole = try XCTUnwrap(job(club, punt))
        XCTAssertLessThan(try XCTUnwrap(job(club, measured(20, yards: 360, lost: 2))).punt, whole.punt)
        var stronger = club
        let i = try XCTUnwrap(stronger.players.firstIndex { $0.id == incumbent.id })
        stronger.players[i].skills = Skills(power: 99, speed: 99, technique: 99, awareness: 99, hands: 99, stamina: 99)
        XCTAssertNil(job(stronger, punt))
        stronger.players[i].weeksOut = 4
        let temporary = try XCTUnwrap(job(stronger, punt))
        XCTAssertEqual(temporary.punt, whole.punt * 4 / 18, accuracy: 0.0001)
        var kick = measured(30, yards: 1110, kick: true)
        let base = job(club, kick)
        kick.puntMuffs = PuntMuffLine(fumbles: 3, lost: 3)
        XCTAssertNotNil(base)
        XCTAssertEqual(job(club, kick), base)
    }

    func testProposedScrimmageStarterIsNotPricedAsAnIdleFifthReceiver() {
        let (club, player, _) = example()
        var reserve = club
        reserve.players.append(player)
        let sample = measured(22, yards: 385)
        let actualReserve = ReturnJobValue.assess(player, club: reserve, film: sample, weeks: 18, filmFor: { _ in PlayerLine() }, read: noFilm(reserve))
        XCTAssertNotNil(actualReserve)
        let projectedArrival = ReturnJobValue.assess(player, club: club, film: sample, weeks: 18, filmFor: { _ in PlayerLine() }, read: noFilm(club))
        XCTAssertNil(projectedArrival)
        XCTAssertFalse(club.players.contains { $0.id == player.id })
    }

    func testReservePriorityComparesSpecialTeamsWorkOnlyWhenTheOfferIsFunded() throws {
        let (club, player, _) = example()
        var career = Career(seed: 111_428)
        career.prepareManagement()
        let ledger = try XCTUnwrap(career.market)
        let terms = try Deal(annual: 1_250, years: 2, guaranteed: 1_800, shape: .even)
        let plain = Valuation(estimate: 1_250, projectedGrade: 58, expectedRole: 0.22, fit: "", evidence: "")
        var withJob = plain
        withJob.returnJob = ReturnJobValue(kickoff: 0, punt: 0.45)
        func bid(_ value: Valuation, room: [Int]) -> (terms: Deal, priority: Double, note: String?)? {
            RivalMarketSearch.reserveOffer(terms, player: player, club: club, value: value, personal: plain,
                                          market: ledger, funding: room, budget: 1_250)
        }
        let without = try XCTUnwrap(bid(plain, room: [2_000, 2_000]))
        let additional = try XCTUnwrap(bid(withJob, room: [2_000, 2_000]))
        XCTAssertGreaterThan(additional.priority, without.priority)
        XCTAssertEqual(additional.terms, without.terms)
        XCTAssertNil(bid(withJob, room: [2_000, 750]))
    }
}
