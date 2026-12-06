import Foundation
import XCTest
@testable import PersonnelCore

/// The special-teams coordinator's grades reach the kicking game (#230).
final class SpecialTeamsCoachingTests: XCTestCase {
    private func coached(_ club: GameClub, teaching: Double?, adaptation: Double? = nil) -> GameClub {
        var club = club
        club.plan.specialTeamsTeaching = teaching
        club.plan.specialTeamsAdaptation = adaptation
        return club
    }

    func testHisTeachingShowsInTheUnitButNotInTheSpecialistsOwnCraft() throws {
        let team = Career(seed: 23_001).clubs[3]
        let strong = try AvailableRoster(coached(team, teaching: 0.93))
        let weak = try AvailableRoster(coached(team, teaching: 0.46))
        let ordinary = try AvailableRoster(coached(team, teaching: 0.70))
        let unknown = try AvailableRoster(coached(team, teaching: nil))
        let kicker = unknown.specialist(.k), punter = unknown.specialist(.p)
        let kickReturner = unknown.returner(for: .kickoff), puntReturner = unknown.returner(for: .punt)
        let units: [(SpecialTeamsUnit, Athlete?, Int)] = [
            (.kickProtection, kicker, 1), (.kickRush, nil, 0), (.puntCoverage, punter, 1),
            (.puntReturn, puntReturner, 1), (.kickoffCoverage, kicker, 1), (.kickoffReturn, kickReturner, 1)
        ]
        for (duty, specialist, ownCraft) in units {
            let high = strong.specialTeams(duty, specialist: specialist)
            let low = weak.specialTeams(duty, specialist: specialist)
            let raw = unknown.specialTeams(duty, specialist: specialist)
            // The coach changes how the unit plays, not who the staff sends out.
            XCTAssertEqual(high.map(\.id), raw.map(\.id), "\(duty)")
            XCTAssertEqual(low.map(\.id), raw.map(\.id), "\(duty)")
            XCTAssertEqual(ordinary.specialTeams(duty, specialist: specialist), raw, "\(duty)")
            for slot in raw.indices {
                if slot < ownCraft {
                    XCTAssertEqual(high[slot].skills, raw[slot].skills, "\(duty) specialist")
                    XCTAssertEqual(low[slot].skills, raw[slot].skills, "\(duty) specialist")
                } else {
                    XCTAssertGreaterThanOrEqual(high[slot].skills.technique, raw[slot].skills.technique, "\(duty) \(slot)")
                    XCTAssertLessThanOrEqual(low[slot].skills.technique, raw[slot].skills.technique, "\(duty) \(slot)")
                    XCTAssertEqual(high[slot].skills.speed, raw[slot].skills.speed)
                }
            }
            let lift = zip(high, low).dropFirst(ownCraft).reduce(0.0) { $0 + $1.0.skills.technique - $1.1.skills.technique }
            XCTAssertGreaterThan(lift / Double(raw.count - ownCraft), 10, "\(duty)")
        }
        XCTAssertEqual(strong.club.players, team.players)
    }

    func testTheWeeklyPlanCarriesTheCurrentCoordinatorsGrades() throws {
        var career = Career(seed: 23_002)
        let club = 5, rival = 6
        let index = try XCTUnwrap(career.staffOffice?.staffs[club].firstIndex { $0.role == .special })
        career.staffOffice?.staffs[club][index].teaching = 91
        career.staffOffice?.staffs[club][index].adaptation = 48
        let plan = career.weeklyPlan(for: club, against: rival).team.plan
        XCTAssertEqual(try XCTUnwrap(plan.specialTeamsTeaching), 0.91, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(plan.specialTeamsAdaptation), 0.48, accuracy: 1e-9)
        career.refreshScheme(club)
        XCTAssertEqual(try XCTUnwrap(career.clubs[club].plan.specialTeamsTeaching), 0.91, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(career.clubs[club].plan.specialTeamsAdaptation), 0.48, accuracy: 1e-9)
    }

    func testAStrongTeacherWinsTheKickingGameOverManyPairedGames() throws {
        let career = Career(seed: 23_003)
        // Same rosters and seeds; only the home coordinator's teaching changes.
        var strongReturns = (0, 0), weakReturns = (0, 0), strongAllowed = (0, 0), weakAllowed = (0, 0)
        for game in 0..<120 {
            let home = career.clubs[(2 * game) % 32], away = career.clubs[(2 * game + 1) % 32]
            for teaching in [0.93, 0.46] {
                var match = try FootballGame(home: coached(home, teaching: teaching), away: coached(away, teaching: 0.70),
                                             seed: UInt64(9_000 + game))
                let record = match.finish()
                for event in record.events {
                    if event.kind == .kickoff, let yards = event.returnYards {
                        let homeReturn = event.offenseID == home.id
                        switch (teaching > 0.7, homeReturn) {
                        case (true, true): strongReturns.0 += 1; strongReturns.1 += yards
                        case (false, true): weakReturns.0 += 1; weakReturns.1 += yards
                        case (true, false): strongAllowed.0 += 1; strongAllowed.1 += yards
                        case (false, false): weakAllowed.0 += 1; weakAllowed.1 += yards
                        }
                    }
                }
            }
        }
        func average(_ line: (Int, Int)) -> Double { Double(line.1) / Double(max(1, line.0)) }
        XCTAssertGreaterThan(strongReturns.0, 300)
        XCTAssertGreaterThan(average(strongReturns), average(weakReturns) + 0.5)
        XCTAssertLessThan(average(strongAllowed), average(weakAllowed) - 0.5)
    }

    func testPuntCoverageTeachingImprovesNetFromTheSameFieldPosition() throws {
        let career = Career(seed: 23_003)
        var strongNet = 0, weakNet = 0
        // Pair the first punt itself. Earlier scrimmage results can otherwise change which
        // team punts, the field position and the decisions available to the punting unit.
        for trial in 0..<384 {
            let home = career.clubs[trial % 32], away = career.clubs[(trial + 1) % 32]
            let spot = 22 + (trial % 16)
            func net(teaching: Double) throws -> Int {
                var game = try FootballGame(home: coached(home, teaching: teaching), away: coached(away, teaching: 0.70),
                                            seed: UInt64(9_000 + trial), fourthQuarterSeconds: 65,
                                            homeDriveAt: spot, homeTimeouts: 0, homeDown: 4, yardsToGo: 9)
                let punt = try XCTUnwrap(game.advance())
                XCTAssertEqual(punt.kind, .punt)
                return try XCTUnwrap(punt.puntFieldPosition?.netYards)
            }
            strongNet += try net(teaching: 0.93)
            weakNet += try net(teaching: 0.46)
        }
        XCTAssertGreaterThan(strongNet, weakNet)
    }

    func testAnAdaptableCoordinatorKicksAwayFromAReturnerTheFilmFlags() throws {
        let career = Career(seed: 23_004)
        var avoided = [0, 0], punts = [0, 0]
        for game in 0..<80 {
            let home = career.clubs[(2 * game) % 32], away = career.clubs[(2 * game + 1) % 32]
            for (index, adaptation) in [0.93, 0.46].enumerated() {
                var kicking = coached(home, teaching: 0.70, adaptation: adaptation)
                kicking.plan.opponentPuntReturns = Dictionary(uniqueKeysWithValues: away.players.map { ($0.id, 10.0) })
                var match = try FootballGame(home: kicking, away: away, seed: UInt64(41_000 + game))
                for event in match.finish().events where event.kind == .punt && event.offenseID == home.id {
                    guard let aim = event.puntChart?.placement?.aim else { continue }
                    punts[index] += 1
                    if aim == .avoidReturn { avoided[index] += 1 }
                }
            }
        }
        XCTAssertGreaterThan(punts[1], 150)
        XCTAssertGreaterThan(Double(avoided[0]) / Double(punts[0]), Double(avoided[1]) / Double(punts[1]) + 0.05)
    }
}
