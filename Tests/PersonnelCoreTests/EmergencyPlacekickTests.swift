import XCTest
@testable import PersonnelCore

final class EmergencyPlacekickTests: XCTestCase {
    private let league = Career(seed: 84011)

    func testListedKickerKeepsHisPracticedRangeAndExtraPointStrike() throws {
        for team in league.clubs {
            let player = try XCTUnwrap(team.depth(at: .k).first)
            let ability = Placekicking(player)
            XCTAssertEqual(ability.range, 49 + Int(player.skills.power / 6.5))
            XCTAssertEqual(ability.extraPoint, chance(0.94 + (player.skills.technique - 65) * 0.002))
            let attempts = [19, 33, 44, 58, 64].map(ability.accuracy(from:))
            XCTAssertTrue(zip(attempts, attempts.dropFirst()).allSatisfy(>))
        }
    }

    func testKickCarryDependsOnTheLegNearItsLimitAndAimStillMatters() throws {
        var player = try XCTUnwrap(league.clubs[0].depth(at: .k).first)
        player.skills.technique = 80
        player.skills.power = 46
        let shorterLeg = Placekicking(player)
        player.skills.power = 96
        let longerLeg = Placekicking(player)
        XCTAssertEqual(shorterLeg.extraPoint, longerLeg.extraPoint)
        XCTAssertLessThan(abs(longerLeg.accuracy(from: 25) - shorterLeg.accuracy(from: 25)), 0.001)
        XCTAssertGreaterThan(longerLeg.accuracy(from: 56) - shorterLeg.accuracy(from: 56), 0.07)
        player.skills.technique = 40
        XCTAssertLessThan(Placekicking(player).accuracy(from: 45), longerLeg.accuracy(from: 45))
    }

    func testLongFourthDownBalancesAReachableKickAFirstDownAndAFieldPositionPunt() throws {
        let team = league.clubs[0], attackers = try AvailableRoster(team), defenders = try AvailableRoster(league.clubs[1])
        var kicker = try XCTUnwrap(team.depth(at: .k).first)
        kicker.skills.technique = 92
        kicker.skills.power = 96
        let strong = Placekicking(kicker)
        kicker.skills.power = 45
        let weak = Placekicking(kicker)
        var staff = team.plan
        staff.fourthDownWillingness = 0.6
        func call(_ leg: Placekicking, _ spot: Int, _ toGo: Int, _ draw: Double) -> Placekicking.FourthDownUnit? {
            leg.longFourthDown(spot: spot, toGo: toGo, quarter: 2, seconds: 450, scoreMargin: 0,
                               offense: attackers, defense: defenders, staff: staff, draw: draw)
        }
        XCTAssertEqual(call(strong, 61, 12, 0.5), .kick)
        XCTAssertEqual(call(weak, 58, 12, 0.5), .punt)
        XCTAssertEqual(call(weak, 58, 3, 0), .offense)
        XCTAssertNil(call(strong, 61, 1, 0.5))
        XCTAssertEqual(call(strong, 81, 10, 0.5), .kick)
    }

    func testAChanceToScoreNowCutsTheFieldGoalPremium() throws {
        let team = league.clubs[0]
        let attackers = try AvailableRoster(team)
        let defenders = try AvailableRoster(league.clubs[1])
        let kicker = Placekicking(attackers.placekicker)
        var staff = team.plan
        staff.fourthDownWillingness = 0.5
        staff.situationalJudgment = nil

        func calledOffense(spot: Int) -> Int {
            (0..<1_000).count { draw in
                kicker.longFourthDown(spot: spot, toGo: 4, quarter: 1, seconds: 450, scoreMargin: 0,
                    offense: attackers, defense: defenders, staff: staff, draw: Double(draw) / 1_000) == .offense
            }
        }

        let goalToGo = calledOffense(spot: 96)
        XCTAssertGreaterThan(goalToGo, calledOffense(spot: 95))
        XCTAssertLessThan(goalToGo, 1_000)
    }

    func testFourthDownWillingnessRespondsToStaffAndTimeLeftForAnotherDrive() throws {
        let team = league.clubs[0]
        let attackers = try AvailableRoster(team)
        let defenders = try AvailableRoster(league.clubs[1])
        let kicker = Placekicking(attackers.placekicker)
        func tries(willingness: Double, spot: Int = 62, toGo: Int = 5,
                   seconds: Int = 710, margin: Int = 0, timeouts: Int = 3) -> Int {
            var staff = team.plan
            staff.fourthDownWillingness = willingness
            // An ordinary judge, so only the willingness and the clock move the choice (#489).
            staff.situationalJudgment = nil
            return (1..<100).count { draw in
                kicker.longFourthDown(spot: spot, toGo: toGo, quarter: 4, seconds: seconds,
                    scoreMargin: margin, timeouts: timeouts, offense: attackers, defense: defenders,
                    staff: staff, draw: Double(draw) / 100) == .offense
            }
        }
        XCTAssertGreaterThan(tries(willingness: 0.9), tries(willingness: 0.1))
        XCTAssertGreaterThan(tries(willingness: 0.5), tries(willingness: 0.5, spot: 41))
        XCTAssertGreaterThan(tries(willingness: 0.5), tries(willingness: 0.5, toGo: 10))
        XCTAssertGreaterThan(tries(willingness: 0.5, seconds: 240, margin: -7),
                             tries(willingness: 0.5, margin: -7))
        XCTAssertGreaterThan(tries(willingness: 0.5, seconds: 280, margin: -7, timeouts: 0),
                             tries(willingness: 0.5, seconds: 280, margin: -7))
        XCTAssertGreaterThan(tries(willingness: 0.5, seconds: 240, margin: -7),
                             tries(willingness: 0.5, seconds: 240, margin: -2))
    }

    func testHealthyTrainedFieldPlayerCanKickWhilePunterHoldsAndStarterReturns() throws {
        let pool = league.clubs.flatMap(\.players)
        let backup = try XCTUnwrap(pool.first { $0.position != .p && $0.position != .k && $0.position != .qb && Placekicking($0).experience == .practiced })
        let punter = try XCTUnwrap(pool.first { $0.position == .p && Placekicking($0).experience == .emergency })
        var team = league.clubs[0]
        let starter = try XCTUnwrap(team.depth(at: .k).first)
        team.players.removeAll { $0.position == .p || ($0.position == .k && $0.id != starter.id)
            || ($0.position != .k && Placekicking($0).experience == .practiced) }
        team.players.append(contentsOf: [punter, backup])
        var roster = try AvailableRoster(team)
        XCTAssertEqual(roster.placekicker.id, starter.id)
        XCTAssertTrue(roster.withdraw(starter))
        XCTAssertEqual(roster.placekicker.id, backup.id)
        XCTAssertLessThan(Placekicking(backup).range, Placekicking(starter).range)
        XCTAssertLessThan(Placekicking(backup).extraPoint, Placekicking(starter).extraPoint)
        var attempt = PlayEvent(id: 0, quarter: 2, seconds: 329, offenseID: team.id, down: 1, toGo: 1, spot: 99, kind: .run, yards: 1)
        attempt.points = 6
        attempt.scoringTeam = team.id
        var draw = RandomSource(seed: 38)
        Conversion.kick(&attempt, scoring: roster, defending: try AvailableRoster(league.clubs[1]), result: 0.2, draw: &draw)
        XCTAssertEqual(attempt.extraPointKickerID, backup.id)
        let unit = try XCTUnwrap(attempt.extraPointPersonnel?.kicking)
        XCTAssertEqual(Array(unit.prefix(2)), [backup.id, punter.id])
        XCTAssertEqual(Set(unit).count, 11)
        XCTAssertEqual(attempt.points, 7)
        let loaded = try JSONDecoder().decode(GameClub.self, from: JSONEncoder().encode(team))
        XCTAssertEqual(try AvailableRoster(loaded).placekicker.id, starter.id)
        XCTAssertEqual(backup.placekickReport, loaded.players.first { $0.id == backup.id }?.placekickReport)
        XCTAssertTrue(roster.withdraw(backup))
        XCTAssertNotEqual(roster.placekicker.id, backup.id)
    }

    func testEmergencyFourthDownWeighsLikelyTouchbackAndYardsToGo() throws {
        let players = league.clubs.flatMap(\.players)
        let punter = try XCTUnwrap(players.first { $0.position == .p && Placekicking($0).experience == .emergency })
        let fallback = Placekicking(punter), plan = league.clubs[0].plan
        XCTAssertTrue(fallback.keepOffense(spot: 81, toGo: 11, punter: punter, staff: plan, draw: 0))
        XCTAssertTrue(fallback.keepOffense(spot: 78, toGo: 4, punter: punter, staff: plan, draw: 0))
        XCTAssertFalse(fallback.keepOffense(spot: 51, toGo: 15, punter: punter, staff: plan, draw: 1))
        let specialist = try XCTUnwrap(league.clubs[0].depth(at: .k).first)
        XCTAssertFalse(Placekicking(specialist).keepOffense(spot: 81, toGo: 11, punter: punter, staff: plan, draw: 0))
    }

    func testOlderTryDoesNotAcquireAnEmergencyKicker() throws {
        let old = Data(#"{"afterSix":-5,"goForTwo":true}"#.utf8)
        XCTAssertNil(try JSONDecoder().decode(TryCall.self, from: old).emergencyKickerID)
        var play = PlayEvent(id: 1, quarter: 3, seconds: 89, offenseID: 0, down: 2, toGo: 1, spot: 99, kind: .run, yards: 1)
        play.points = 6
        play.scoringTeam = 0
        play.tryCall = TryCall(afterSix: -5, goForTwo: true, emergencyKickerID: 701)
        let film = play.film(name: { "Player \($0)" })
        XCTAssertEqual(film.chart.first { $0.label == "Emergency kicker" }?.value, "Player 701")
        XCTAssertNil(play.extraPointKickerID)
    }

    func testStaffUsesActualReplacementRangeOnFinalKickAndEarlierFourthDown() throws {
        var team = league.clubs[4]
        let opposition = league.clubs[6]
        let specialist = try AvailableRoster(team).placekicker
        for i in team.players.indices where team.players[i].position == .k || team.players[i].position == .p { team.players[i].weeksOut = 1 }
        let emergency = try AvailableRoster(team).placekicker
        let fallback = Placekicking(emergency)
        let beyond = fallback.range + 5
        XCTAssertLessThan(beyond, Placekicking(specialist).range)
        let spot = 117 - beyond
        let plan = team.plan
        func fourth(_ player: Athlete) -> Bool? {
            plan.kickBeforeLastPossession(quarter: 4, seconds: 16, margin: -10, down: 4, toGo: 8, spot: spot,
                                          timeouts: 0, kicker: player, draw: 0.8)
        }
        XCTAssertEqual(fourth(specialist), true)
        XCTAssertEqual(fourth(emergency), false)
        var outOfRange = try FootballGame(home: team, away: opposition, seed: 1, fourthQuarterSeconds: 4,
                                          homeDriveAt: spot, homeTimeouts: 0)
        let continued = try XCTUnwrap(outOfRange.advance())
        XCTAssertFalse([PlayKind.fieldGoal, .missedKick].contains(continued.kind))
        var inRange = try FootballGame(home: team, away: opposition, seed: 1, fourthQuarterSeconds: 4,
                                       homeDriveAt: 117 - fallback.range, homeTimeouts: 0)
        let tried = try XCTUnwrap(inRange.advance())
        XCTAssertTrue([PlayKind.fieldGoal, .missedKick].contains(tried.kind))
        XCTAssertEqual(tried.carrierID, emergency.id)
        XCTAssertEqual(tried.offensiveUnit.first, emergency.id)
    }
}
