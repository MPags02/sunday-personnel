import Foundation
import XCTest
@testable import PersonnelCore

final class OrdinaryKickoffTests: XCTestCase {
    func testARealKickRecordsItsLegalStartAndOnlyALiveReturnGoesInTheBox() throws {
        let league = Career(seed: 118307)
        var seen = Set<String>()
        for seed in 1...3000 {
            var game = try FootballGame(home: league.clubs[0], away: league.clubs[1], seed: UInt64(seed))
            let kick = try XCTUnwrap(game.advance())
            let chart = try XCTUnwrap(kick.kickoffPlacement)
            guard seen.insert(chart.finish.rawValue).inserted else { continue }
            XCTAssertNil(kick.onside)
            XCTAssertNil(kick.safetyKick)
            XCTAssertTrue(kick.defensiveUnit.contains(chart.kickerID))
            XCTAssertEqual(Set(kick.offensiveUnit).count, 11)
            XCTAssertEqual(Set(kick.defensiveUnit).count, 11)
            let film = kick.film(name: { "Player \($0)" })
            XCTAssertTrue(film.credits.contains { $0.value == "Player \(chart.kickerID)" })
            XCTAssertTrue(film.chart.contains { $0.label == "Kick call" })
            let returns = game.record.players.values.reduce(0) { $0 + ($1.returnBreakdown?.kickoffs.attempts ?? 0) }
            switch chart.finish {
            case .returned:
                let runner = try XCTUnwrap(kick.returnerID)
                XCTAssertEqual(returns, 1)
                XCTAssertEqual(game.record.players[runner]?.returnBreakdown?.kickoffs.yards, kick.returnYards)
                if kick.points == 0 {
                    let fielding = try XCTUnwrap(chart.fieldedAt)
                    let yards = try XCTUnwrap(kick.returnYards)
                    XCTAssertEqual(game.advance()?.spot, fielding + yards)
                }
            case .deepTouchback, .bouncedTouchback, .shortOfZone, .sideline:
                XCTAssertEqual(returns, 0)
                XCTAssertNil(kick.returnerID)
                XCTAssertNil(kick.returnYards)
                let expected = chart.finish == .deepTouchback ? 35 : chart.finish == .bouncedTouchback ? 20 : 40
                XCTAssertEqual(game.advance()?.spot, expected)
                XCTAssertTrue(film.result.contains(String(expected)))
                if chart.finish == .bouncedTouchback { XCTAssertTrue((1...20).contains(chart.firstLanding)) }
            }
            let bytes = try JSONEncoder().encode(kick)
            XCTAssertEqual(try JSONDecoder().decode(PlayEvent.self, from: bytes), kick)
            var legacy = try XCTUnwrap(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
            legacy.removeValue(forKey: "kickoffPlacement")
            let older = try JSONDecoder().decode(PlayEvent.self, from: JSONSerialization.data(withJSONObject: legacy))
            XCTAssertNil(older.kickoffPlacement)
            XCTAssertFalse(older.film(name: { _ in "Player" }).chart.contains { $0.label == "Kick call" })
            if seen.count == 5 { break }
        }
        XCTAssertEqual(seen, ["returned", "deepTouchback", "bouncedTouchback", "shortOfZone", "sideline"])
    }

    func testLateLeadingKickingTeamCanSquibAfterScoring() throws {
        let league = Career(seed: 963843)
        let home = league.clubs[0], away = league.clubs[1]
        for seed in 1...1600 {
            var game = try FootballGame(home: home, away: away, seed: UInt64(seed),
                fourthQuarterSeconds: 14, homeDriveAt: 98, homeTimeouts: 2, homeDeficit: 1)
            guard let score = game.advance(), score.scoringTeam == home.id, score.points >= 6,
                  !game.record.final, let kick = game.advance(), kick.kickoffPlacement?.call == .squib else { continue }
            XCTAssertEqual(kick.kind, .kickoff)
            XCTAssertEqual(kick.offenseID, away.id)
            XCTAssertGreaterThan(game.record.homePoints, game.record.awayPoints)
            XCTAssertNil(kick.onside)
            XCTAssertNil(kick.safetyKick)
            XCTAssertTrue(kick.film(name: { "Player \($0)" }).chart.contains { $0.value == "Squib kick" })
            return
        }
        XCTFail("Expected the leading club to call a low kick after a late go-ahead touchdown.")
    }

    func testTheStaffChangesItsKickForItsCoverageOpponentAndRemainingTime() throws {
        let league = Career(seed: 963843)
        let club = league.clubs[0], receiver = league.clubs[1]
        let coverage = try AvailableRoster(club), unit = try AvailableRoster(receiver)
        var kicker = coverage.specialist(.k)
        kicker.skills.technique = 65
        let deep = unit.kickoffReceivers(wear: [:], kicker: kicker, seed: 1)
        let blockers = unit.specialTeams(.kickoffReturn, specialist: deep.fielding, partner: deep.partner, wear: [:])
        let defenders = coverage.specialTeams(.kickoffCoverage, specialist: kicker, wear: [:])
        func work(speed: Double, aggression: Double, quarter: Int, seconds: Int, lead: Int) -> (zone: Int, low: Int, net: Double) {
            var back = deep.fielding, plan = club.plan
            back.skills.speed = speed
            plan.aggression = aggression
            let play = OrdinaryKickoff(kicker: kicker, returner: back, blockers: blockers, coverage: defenders,
                                       staff: plan, quarter: quarter, seconds: seconds, kickingLead: lead)
            var zone = 0, low = 0, starts = [Int]()
            for seed in 1...1800 {
                var draw = RandomSource(seed: UInt64(seed))
                let result = play.play(random: &draw)
                if result.chart.call == .landingZone { zone += 1 }
                if result.chart.call == .squib { low += 1 }
                if let from = result.chart.fieldedAt, let gain = result.yards, from + gain < 100 {
                    starts.append(from + gain)
                }
            }
            return (zone, low, Double(starts.reduce(0, +)) / Double(starts.count))
        }
        let cautious = work(speed: 80, aggression: 0.15, quarter: 1, seconds: 800, lead: 0)
        let aggressive = work(speed: 80, aggression: 0.85, quarter: 1, seconds: 800, lead: 0)
        let dangerous = work(speed: 98, aggression: 0.15, quarter: 1, seconds: 800, lead: 0)
        let late = work(speed: 80, aggression: 0.15, quarter: 4, seconds: 8, lead: 2)
        XCTAssertGreaterThan(aggressive.zone, cautious.zone + 120)
        XCTAssertLessThan(dangerous.zone, cautious.zone - 100)
        XCTAssertGreaterThan(dangerous.net, cautious.net + 1)
        XCTAssertEqual(cautious.low, 0)
        XCTAssertGreaterThan(late.low, 0)
        XCTAssertLessThan(late.zone, cautious.zone)
        XCTAssertTrue(OnsideKick.shouldDeclare(quarter: 4, seconds: 8, deficit: 7, timeouts: 0, aggression: 0.15))
    }
}
