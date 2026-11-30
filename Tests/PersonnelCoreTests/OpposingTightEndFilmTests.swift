import XCTest
@testable import PersonnelCore

final class OpposingTightEndFilmTests: XCTestCase {
    func testCoordinatorMatchesTheTwoEndsActuallyOnTheField() throws {
        let league = Career(seed: 76214)
        let roster = try AvailableRoster(league.clubs[0])
        let twoEnds = roster.offensiveUnit(twoEnds: true, wear: [:])
        let threeWide = roster.offensiveUnit(twoEnds: false, wear: [:])
        let ends = twoEnds.filter { $0.position == .te }
        XCTAssertEqual(ends.count, 2)
        var staff = league.clubs[1].plan
        staff.defensiveAdaptation = 0.8
        func rate(_ group: [Athlete], spot: Int = 40) -> Double {
            staff.nickelRate(against: group, quarter: 1, seconds: 600, margin: 0, down: 1, distance: 10, spot: spot)
        }
        let usual = rate(twoEnds), normalRedZone = rate(twoEnds, spot: 98), usualWide = rate(threeWide)
        staff.opponentTightEndTargetRates = [ends[0].id: 0.26]
        XCTAssertEqual(rate(twoEnds), usual)
        staff.opponentTightEndTargetRates?[ends[1].id] = 0.20
        let receivingPair = rate(twoEnds)
        XCTAssertGreaterThan(receivingPair, usual)
        XCTAssertLessThan(rate(twoEnds, spot: 98) - normalRedZone, receivingPair - usual)
        XCTAssertEqual(rate(threeWide), usualWide)
        let draw = (usual + receivingPair) / 2
        XCTAssertEqual(staff.package(against: twoEnds, quarter: 1, seconds: 600, margin: 0,
                                     down: 1, distance: 10, spot: 40, draw: draw), .nickel)
        staff.opponentTightEndTargetRates?[ends[1].id] = 0.04
        XCTAssertLessThan(rate(twoEnds), usual)
        XCTAssertEqual(staff.package(against: twoEnds, quarter: 1, seconds: 600, margin: 0,
                                     down: 1, distance: 10, spot: 40, draw: draw), .base)
    }

    func testTheWeeklyFileOnlyContainsEarlierWorkForThisClubAndCaller() throws {
        var league = Career(seed: 76214)
        let home = league.clubs[0], away = league.clubs[1]
        var match = try FootballGame(home: home, away: away, seed: 8011)
        let game = match.finish()
        league.recordTightEndFilm(game)
        let homeFilm = try XCTUnwrap(league.tightEndFilmByClub?[home.id]?.first)
        for end in home.depth(at: .te) {
            let plays = game.events.filter {
                $0.offenseID == home.id && $0.pass != nil && $0.spike != true && $0.offensiveUnit.contains(end.id)
            }
            XCTAssertEqual(homeFilm.players[end.id]?.dropbacks ?? 0, plays.count)
            XCTAssertEqual(homeFilm.players[end.id]?.targets ?? 0, plays.filter { $0.targetID == end.id }.count)
        }
        league.recordTightEndFilm(game)
        XCTAssertEqual(league.tightEndFilmByClub?[home.id]?.count, 1)
        XCTAssertNil(league.scoutedTightEndRates(for: home.id))
        let end = home.depth(at: .te)[0].id
        let calledBy = league.staffOffice?.offensiveCaller(at: home.id)?.id
        let prior = TightEndGameFilm(year: league.year, week: 1, playCaller: calledBy,
                                     players: [end: .init(targets: 12, dropbacks: 60)])
        league.tightEndFilmByClub = [home.id: [prior]]
        league.week = 2
        let plan = league.weeklyPlan(for: away.id, against: home.id).team.plan
        XCTAssertEqual(try XCTUnwrap(plan.opponentTightEndTargetRates?[end]), (12 + 2.88) / 84, accuracy: 0.00001)
        XCTAssertNil(league.scoutedTightEndRates(for: away.id))
        let saved = try PropertyListEncoder().encode(league)
        var resumed = try PropertyListDecoder().decode(Career.self, from: saved)
        XCTAssertEqual(resumed.scoutedTightEndRates(for: home.id), league.scoutedTightEndRates(for: home.id))
        resumed.tightEndFilmByClub?[home.id] = [.init(year: league.year, week: 1, playCaller: -800,
                                                      players: prior.players)]
        XCTAssertNil(resumed.scoutedTightEndRates(for: home.id))
        league.week = 10
        XCTAssertNil(league.scoutedTightEndRates(for: home.id))
    }
}
