import Foundation
import XCTest

#if BREAKUP_CANDIDATE
if ProcessInfo.processInfo.environment["BREAKUP_TESTS"] == "1" {
    XCTMain([
        testCase([
            ("testTrackingAndPlacementDecideWhetherTheMarkerCanTouchTheBall", MarkerBreakupTests.testTrackingAndPlacementDecideWhetherTheMarkerCanTouchTheBall),
            ("testTheMarkersPositionDecidesWhichMissesHeCanReach", MarkerBreakupTests.testTheMarkersPositionDecidesWhichMissesHeCanReach),
            ("testAMarkerWhoReachedAnOpenReadCanBreakUpACatchableBall", MarkerBreakupTests.testAMarkerWhoReachedAnOpenReadCanBreakUpACatchableBall),
        ]),
        testCase([
            ("testTheNearSafetyCanPlayTheBallWhileTheOriginalReceiverAssignmentStaysVisible", CatchPointCreditTests.testTheNearSafetyCanPlayTheBallWhileTheOriginalReceiverAssignmentStaysVisible),
            ("testArrivingSafetyUsesHisOwnTechniqueAndHandsOnAnAlreadyIncompleteThrow", CatchPointCreditTests.testArrivingSafetyUsesHisOwnTechniqueAndHandsOnAnAlreadyIncompleteThrow),
        ]),
        testCase([
            ("testHandsDecideAReachedChanceWithoutOpeningTheRouteOrMovingItsThrow", InterceptionOpportunityTests.testHandsDecideAReachedChanceWithoutOpeningTheRouteOrMovingItsThrow),
        ]),
        testCase([
            ("testTheReceiverAndHisMarkerPlayTheSameShortBall", UnderthrownDeepBallTests.testTheReceiverAndHisMarkerPlayTheSameShortBall),
            ("testTheReceiversStopCountsInTheRaceToTheBall", UnderthrownDeepBallTests.testTheReceiversStopCountsInTheRaceToTheBall),
            ("testTheReceiversAwarenessAndTechniqueDecideHowOftenHeGetsBack", UnderthrownDeepBallTests.testTheReceiversAwarenessAndTechniqueDecideHowOftenHeGetsBack),
            ("testAnAdjustedThrowIsAnOpenDeepRouteChartedWhereItWasCaught", UnderthrownDeepBallTests.testAnAdjustedThrowIsAnOpenDeepRouteChartedWhereItWasCaught),
        ]),
        testCase([
            ("testPressureCoverageAndBreakupsFollowTheActualThrow", PlayFilmTests.testPressureCoverageAndBreakupsFollowTheActualThrow),
        ]),
        testCase([
            ("testTacklesMatchTheFirstPressureReferenceOnComparableCalls", TacklePressureReferenceTests.testTacklesMatchTheFirstPressureReferenceOnComparableCalls),
        ]),
        testCase([
            ("testUnblockedRushersMeetTheirOwnFirstPressureExpectation", UnblockedRushReferenceTests.testUnblockedRushersMeetTheirOwnFirstPressureExpectation),
            ("testThreeStepDropsMeetTheirOwnFirstPressureRate", UnblockedRushReferenceTests.testThreeStepDropsMeetTheirOwnFirstPressureRate),
        ]),
        testCase([
            ("testEarlyContactThroughTheReceiverDiffersFromAReachToTheBall", DefensivePassInterferenceTests.testEarlyContactThroughTheReceiverDiffersFromAReachToTheBall),
            ("testRestrictionInFlightCanEndBeforeTheBallReachesTheReceiver", DefensivePassInterferenceTests.testRestrictionInFlightCanEndBeforeTheBallReachesTheReceiver),
            ("testAcceptedFlagsAwardFirstDownAndKeepTheCatchPointInGameFilm", DefensivePassInterferenceTests.testAcceptedFlagsAwardFirstDownAndKeepTheCatchPointInGameFilm),
        ]),
        testCase([
            ("testOffensiveInterferenceNeedsAReachableMarkerBeyondOneYard", OffensivePassFoulTests.testOffensiveInterferenceNeedsAReachableMarkerBeyondOneYard),
            ("testLinemanIsJudgedAtTheThrowAndMarksThePreviousSpot", OffensivePassFoulTests.testLinemanIsJudgedAtTheThrowAndMarksThePreviousSpot),
            ("testGroundingNeedsNoOutletAndEnforcesTheActualThrowSpotOrSafety", OffensivePassFoulTests.testGroundingNeedsNoOutletAndEnforcesTheActualThrowSpotOrSafety),
            ("testLivePassPenaltiesReplayOrConsumeTheDownAndSurviveReload", OffensivePassFoulTests.testLivePassPenaltiesReplayOrConsumeTheDownAndSurviveReload),
        ]),
    ])
}
#elseif BREAKUP_CONTROL
if ProcessInfo.processInfo.environment["BREAKUP_TESTS"] == "1" {
    XCTMain([
        testCase([
            ("testTheNearSafetyCanPlayTheBallWhileTheOriginalReceiverAssignmentStaysVisible",
             CatchPointCreditTests.testTheNearSafetyCanPlayTheBallWhileTheOriginalReceiverAssignmentStaysVisible),
            ("testArrivingSafetyUsesHisOwnTechniqueAndHandsOnAnAlreadyIncompleteThrow",
             CatchPointCreditTests.testArrivingSafetyUsesHisOwnTechniqueAndHandsOnAnAlreadyIncompleteThrow)
        ])
    ])
}
#endif

func outcomeDigest(_ record: GameRecord) -> UInt64 {
    var digest: UInt64 = 14_695_981_039_346_656_037
    for play in record.events {
        let field = [play.id, play.quarter, play.seconds, play.offenseID, play.down, play.toGo, play.spot,
                     play.yards, play.points, play.scoringTeam ?? -1, play.returnYards ?? -1,
                     play.injuredID ?? -1, play.recoveryWeeks ?? -1, play.scoringSeconds ?? -1,
                     play.timeoutTeam ?? -1, play.timeoutClock ?? -1, play.firstDown ? 1 : 0]
        let players = [play.passerID, play.targetID, play.carrierID, play.defenderID, play.returnerID]
            .map { String($0 ?? -1) }.joined(separator: ",")
        let outcome = field.map(String.init).joined(separator: ",")
        let pass = play.pass?.result.rawValue ?? ""
        let line = "\(outcome)|\(players)|\(play.kind.rawValue)|\(pass)|\(play.detail)\n"
        for byte in line.utf8 { digest = (digest ^ UInt64(byte)) &* 1_099_511_628_211 }
    }
    return digest
}

let destination = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
var tape = [String]()
var credits = [String]()
var incompletions = 0, throwaways = 0, drops = 0, interceptions = 0
var defensiveFlags = 0, enforcedDefensiveFlags = 0, offensiveFlags = 0
var positions = [Position: Int]()
var depthBands = [String: Int]()
for careerSeed in [39_067, 64_513] as [UInt64] {
    let league = Career(seed: careerSeed)
    let roster = Dictionary(uniqueKeysWithValues: league.clubs.flatMap(\.players).map { ($0.id, $0.position) })
    for fixture in league.schedule {
        let seed = careerSeed &* 1_000 &+ UInt64(fixture.id)
        var match = try FootballGame(home: league.clubs[fixture.home], away: league.clubs[fixture.away], seed: seed)
        let record = match.finish()
        let fixtureKey = "\(careerSeed)\t\(fixture.id)\t\(fixture.home)\t\(fixture.away)\t\(seed)"
        let digest = outcomeDigest(record)
        tape.append("\(fixtureKey)\t\(record.events.count)\t\(record.homePoints)\t\(record.awayPoints)\t\(digest)")
        var eventCredits = [Int: Int]()
        for play in record.events {
            if let foul = play.defensivePassInterference {
                defensiveFlags += 1
                if play.kind == .defensivePenalty {
                    enforcedDefensiveFlags += 1
                    precondition(play.pass == nil && play.yards == foul.enforcedYards(from: play.spot) && play.firstDown)
                }
            }
            if play.offensivePassFoul != nil { offensiveFlags += 1 }
            if play.kind == .interception, play.defenderID != nil { interceptions += 1 }
            if play.kind == .incompletion {
                incompletions += 1
                if play.pass?.result == .thrownAway { throwaways += 1 }
                if play.pass?.drop == true { drops += 1 }
            }
            guard let pass = play.pass, let player = pass.breakupByID else { continue }
            precondition(play.kind == .incompletion && pass.result == .incomplete && pass.drop != true)
            precondition(play.defensiveUnit.contains(player) && pass.breakupContact != nil)
            let film = play.film(name: { String($0) })
            precondition(film.credits.contains { $0.label == "Breakup" && $0.value == String(player) })
            let defense = play.offenseID == record.homeID ? record.awayID : record.homeID
            precondition(BoxStat.passesDefended.contribution(play, for: defense) == 1)
            let position = roster[player]!
            let air = pass.targetAirYards ?? 0
            let band = air < 10 ? "short" : (air < 20 ? "intermediate" : "deep")
            positions[position, default: 0] += 1
            depthBands[band, default: 0] += 1
            eventCredits[player, default: 0] += 1
            credits.append("\(fixtureKey)\t\(play.id)\t\(player)\t\(position.rawValue)\t\(air)\t\(pass.breakupContact!.rawValue)")
        }
        let recordedCredits = record.players.compactMapValues(\.passBreakups)
        precondition(recordedCredits == eventCredits)
    }
}
try (tape.joined(separator: "\n") + "\n").write(to: destination.appendingPathComponent("tape.tsv"), atomically: true, encoding: .utf8)
try (credits.joined(separator: "\n") + "\n").write(to: destination.appendingPathComponent("credits.tsv"), atomically: true, encoding: .utf8)
let teamGames = Double(tape.count * 2)
print("Games \(tape.count), team-games \(tape.count * 2), incompletions \(incompletions), throwaways \(throwaways), drops \(drops), interceptions \(interceptions)")
print(String(format: "Breakups %d, %.3f per team-game, %.2f%% of incompletions; defended passes %.3f per team-game",
             credits.count, Double(credits.count) / teamGames, 100 * Double(credits.count) / Double(incompletions),
             Double(credits.count + interceptions) / teamGames))
print("Defensive interference flags \(defensiveFlags), accepted \(enforcedDefensiveFlags), offensive pass flags \(offensiveFlags)")
print("Positions " + Position.allCases.compactMap { position in positions[position].map { "\(position.rawValue) \($0)" } }.joined(separator: ", "))
print("Depth " + ["short", "intermediate", "deep"].map { "\($0) \(depthBands[$0, default: 0])" }.joined(separator: ", "))
