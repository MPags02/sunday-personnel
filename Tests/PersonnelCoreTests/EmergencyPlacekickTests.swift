import XCTest
@testable import PersonnelCore

final class EmergencyPlacekickTests: XCTestCase {
    private let league = Career(seed: 84011)

    func testListedKickerKeepsHisPracticedRangeAndExtraPointStrike() throws {
        for team in league.clubs {
            let player = try XCTUnwrap(team.depth(at: .k).first)
            let ability = Placekicking(player)
            // His practiced line is the longest kick he still makes at the rate his staff trusts (#402).
            XCTAssertGreaterThanOrEqual(ability.accuracy(from: ability.range), Placekicking.trustedMake)
            XCTAssertLessThan(ability.accuracy(from: ability.range + 1), Placekicking.trustedMake)
            XCTAssertEqual(ability.extraPoint, chance(0.94 + (player.skills.technique - 65) * 0.002))
            let attempts = [19, 33, 44, 58, 64].map(ability.accuracy(from:))
            XCTAssertTrue(zip(attempts, attempts.dropFirst()).allSatisfy(>))
        }
    }

    /// A kicker's practiced range follows his own accuracy: a cleaner strike or a longer leg trusts a longer kick, and
    /// past 55 yards his aim falls off at the full rate again (#402).
    func testPracticedRangeFollowsTheKickersOwnMakeChance() throws {
        var player = try XCTUnwrap(league.clubs[0].depth(at: .k).first)
        player.skills.technique = 70
        player.skills.power = 70
        let ordinary = Placekicking(player)
        player.skills.technique = 90
        let cleaner = Placekicking(player)
        player.skills.technique = 70
        player.skills.power = 95
        let longer = Placekicking(player)
        XCTAssertGreaterThan(cleaner.range, ordinary.range)
        XCTAssertGreaterThanOrEqual(longer.range, ordinary.range)
        // The slower falloff of the middle forties stops at 55: past it, each yard costs the aim the full rate it did
        // before 46. Take the carry out to read the aim alone.
        func aimLogit(_ yards: Int) -> Double {
            let power = 99.0
            let carry = 1 / (1 + exp(-((55 + power / 6.5) - Double(yards)) / 4.2))
            let aim = Placekicking.specialistAccuracy(yards, technique: 80, power: power) / carry
            return log(aim / (1 - aim))
        }
        XCTAssertEqual(aimLogit(56) - aimLogit(60), 4 * 0.125, accuracy: 1e-9)
        XCTAssertEqual(aimLogit(48) - aimLogit(52), 4 * (0.125 - 0.059), accuracy: 1e-9)
    }

    /// The staff's extra trust in a long kick reads how far inside the kicker's leg it is. His accuracy is already in the
    /// make chance, so a cleaner strike with the same leg earns no more trust (#402).
    func testLongKickTrustReadsTheLegNotTheTrustedRange() throws {
        var player = try XCTUnwrap(league.clubs[0].depth(at: .k).first)
        player.skills.power = 90
        player.skills.technique = 60
        let rough = Placekicking(player)
        player.skills.technique = 95
        let clean = Placekicking(player)
        XCTAssertGreaterThan(clean.range, rough.range)
        for distance in 48...60 { XCTAssertEqual(clean.kickTrust(at: distance), rough.kickTrust(at: distance)) }
        XCTAssertGreaterThan(clean.kickTrust(at: 52), clean.kickTrust(at: 58))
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

    func testFourthDownWillingnessRespondsToStaffAndTimeLeftForAnotherDrive() throws {
        let team = league.clubs[0]
        let attackers = try AvailableRoster(team)
        let defenders = try AvailableRoster(league.clubs[1])
        let kicker = Placekicking(attackers.placekicker)
        // A long kick a couple of yards inside his practiced range, so kicking, going and punting are all open (#402).
        let longKick = 117 - (kicker.range - 2)
        func tries(willingness: Double, spot: Int? = nil, toGo: Int = 5,
                   seconds: Int = 710, margin: Int = 0, timeouts: Int = 3) -> Int {
            var staff = team.plan
            staff.fourthDownWillingness = willingness
            return (1..<100).count { draw in
                kicker.longFourthDown(spot: spot ?? longKick, toGo: toGo, quarter: 4, seconds: seconds,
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
