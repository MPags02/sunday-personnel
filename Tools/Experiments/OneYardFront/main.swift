import Foundation
import XCTest

#if SHORT_FRONT_CANDIDATE
if ProcessInfo.processInfo.environment["SHORT_FRONT_TESTS"] == "1" {
    XCTMain([
        testCase([
            ("testFieldSpaceAndPinchedGapsAreIndependent", ShortYardageTests.testFieldSpaceAndPinchedGapsAreIndependent),
            ("testFourthAndOneAndGoalToGoFavorAnInsideSqueeze", ShortYardageTests.testFourthAndOneAndGoalToGoFavorAnInsideSqueeze),
            ("testRunPathsMatchTheLiveAthletesAndAcceptedPenaltiesClearTheAssignment", ShortYardageTests.testRunPathsMatchTheLiveAthletesAndAcceptedPenaltiesClearTheAssignment),
            ("testFieldCompressionTapersAndOlderCarriesKeepTheirRecordedFacts", ShortYardageTests.testFieldCompressionTapersAndOlderCarriesKeepTheirRecordedFacts),
            ("testAWholeYardCarryCannotScoreBeforeTheBallReachesTheGoalLine", ShortYardageTests.testAWholeYardCarryCannotScoreBeforeTheBallReachesTheGoalLine),
        ]),
        testCase([
            ("testShortDistanceCallsUsePersonnelClockAndOffensiveStaff", ShortYardageCallTests.testShortDistanceCallsUsePersonnelClockAndOffensiveStaff),
            ("testLiveSavedEvidenceAndActualShortYardageActionShareTheSnap", ShortYardageCallTests.testLiveSavedEvidenceAndActualShortYardageActionShareTheSnap),
        ]),
        testCase([
            ("testTheCallerCanUseBothConceptsAndRespondToAvailableBlockersAndTheFront", HandoffConceptTests.testTheCallerCanUseBothConceptsAndRespondToAvailableBlockersAndTheFront),
            ("testAPlayedHandoffKeepsItsRealBlockingCallAcrossFilmAndOldSaveDecoding", HandoffConceptTests.testAPlayedHandoffKeepsItsRealBlockingCallAcrossFilmAndOldSaveDecoding),
        ]),
        testCase([
            ("testLegacyCarriesStayUnclassifiedAndTheNamedCallerOwnsThePreference", QuarterbackSneakTests.testLegacyCarriesStayUnclassifiedAndTheNamedCallerOwnsThePreference),
            ("testCallAndFinishUseTheCenterAndQuarterbackAtTheSnap", QuarterbackSneakTests.testCallAndFinishUseTheCenterAndQuarterbackAtTheSnap),
            ("testArmsDoNotMoveThePileAndTheEdgeIsNotTheInsideDefender", QuarterbackSneakTests.testArmsDoNotMoveThePileAndTheEdgeIsNotTheInsideDefender),
        ]),
        testCase([
            ("testLandmarkFrontScrapeAndBoxSafetySelectOnlyAvailableFitters", RunFitArrivalTests.testLandmarkFrontScrapeAndBoxSafetySelectOnlyAvailableFitters),
            ("testRecordedContactAndRoleSurviveReloadAndOlderFilmKeepsItsOriginalTackler", RunFitArrivalTests.testRecordedContactAndRoleSurviveReloadAndOlderFilmKeepsItsOriginalTackler),
            ("testAQuickerReadChangesWhichActualLinebackerReachesTheSameLandmark", RunFitArrivalTests.testAQuickerReadChangesWhichActualLinebackerReachesTheSameLandmark),
        ]),
        testCase([
            ("testTacklesMatchTheFirstPressureReferenceOnComparableCalls", TacklePressureReferenceTests.testTacklesMatchTheFirstPressureReferenceOnComparableCalls),
        ]),
        testCase([
            ("testUnblockedRushersMeetTheirOwnFirstPressureExpectation", UnblockedRushReferenceTests.testUnblockedRushersMeetTheirOwnFirstPressureExpectation),
            ("testThreeStepDropsMeetTheirOwnFirstPressureRate", UnblockedRushReferenceTests.testThreeStepDropsMeetTheirOwnFirstPressureRate),
        ]),
    ])
}
#endif

struct RunCounts {
    var carries = 0, converted = 0, touchdowns = 0
    var fronts = 0, pinched = 0, inside = 0, outside = 0, sneaks = 0, sneakConversions = 0
    var handoffs = 0, handoffConversions = 0, options = 0, optionConversions = 0

    mutating func add(_ play: PlayEvent) {
        let score = play.points >= 6 && play.scoringTeam == play.offenseID
        let conversion = score || play.firstDown
        let touchdown = score && play.contactFumble == nil
        carries += 1
        converted += conversion ? 1 : 0
        touchdowns += touchdown ? 1 : 0
        if let front = play.shortYardage {
            fronts += 1
            if front.pinched { pinched += 1 }
            if front.track == .inside { inside += 1 }
            if front.track == .outside { outside += 1 }
        }
        if play.sneak != nil {
            sneaks += 1
            sneakConversions += conversion ? 1 : 0
        } else if play.readOption?.kept == true {
            options += 1
            optionConversions += conversion ? 1 : 0
        } else {
            handoffs += 1
            handoffConversions += conversion ? 1 : 0
        }
    }

    func tableRow(_ name: String) -> String {
        func percent(_ n: Int, of d: Int) -> String {
            d == 0 ? "—" : String(format: "%.2f%%", 100 * Double(n) / Double(d))
        }
        return "| \(name) | \(carries) | \(percent(converted, of: carries)) | \(percent(touchdowns, of: carries)) | \(percent(pinched, of: fronts)) | \(inside):\(outside) | \(sneakConversions)/\(sneaks) | \(handoffConversions)/\(handoffs) | \(optionConversions)/\(options) |"
    }
}

func designedRun(_ play: PlayEvent) -> Bool {
    guard let type = play.rushingType, play.carrierID != nil else { return false }
    switch type {
    case .optionKeep, .optionGive, .handoff, .sneak: return true
    case .scramble, .kneel: return false
    }
}

let seedList: [UInt64] = [14031, 41059, 56117, 81097, 95173, 110183, 131071, 159503]
var calendar = [String: RunCounts]()
var situations = [String: RunCounts]()
var completed = 0, points = 0, controlled = 0
var sameDecision = [String: Int]()
let periodCases: [(name: String, down: Int, distance: Int, spot: Int)] = [
    ("3rd and 1", 3, 1, 64), ("4th and 1", 4, 1, 64),
    ("3rd and 2", 3, 2, 64), ("4th and 2", 4, 2, 64),
    ("Goal at the 1", 1, 1, 99), ("Goal at the 2", 2, 2, 98),
    ("Goal at the 4", 2, 4, 96), ("Goal at the 7", 2, 7, 93)
]
for leagueSeed in seedList {
    let league = Career(seed: leagueSeed)
    for fixture in league.schedule {
        let seed = leagueSeed &* 100_000 &+ UInt64(fixture.id)
        let home = league.clubs[fixture.home], away = league.clubs[fixture.away]
        var game = try FootballGame(home: home, away: away, seed: seed)
        let record = game.finish()
        completed += 1
        points += record.homePoints + record.awayPoints
        for play in record.events where designedRun(play) {
            if [3, 4].contains(play.down) && (1...2).contains(play.toGo) {
                calendar["Down \(play.down), \(play.toGo) to go", default: .init()].add(play)
            }
            let goal = 100 - play.spot
            if goal == 1 { calendar["At the 1", default: .init()].add(play) }
            if (1...2).contains(goal) { calendar["At the 1–2", default: .init()].add(play) }
            if (1...5).contains(goal) { calendar["At the 1–5", default: .init()].add(play) }
            if (6...10).contains(goal) { calendar["At the 6–10", default: .init()].add(play) }
        }
        for scenario in periodCases {
            for offset: UInt64 in [0, 251, 599] {
                var series = try FootballGame(home: home, away: away, seed: (seed ^ 0xd6a83110981a960b) &+ offset,
                                                fourthQuarterSeconds: 194, homeDriveAt: scenario.spot,
                                                homeTimeouts: 2, homeDeficit: 7, homeDown: scenario.down,
                                                yardsToGo: scenario.distance)
                guard let play = series.advance() else { fatalError("No play in controlled scenario") }
                controlled += 1
                if designedRun(play) { situations[scenario.name, default: .init()].add(play) }
                else { sameDecision[scenario.name, default: 0] += 1 }
            }
        }
    }
}
print("Full games \(completed), points \(points), controlled first snaps \(controlled)")
func printTable(_ title: String, _ data: [String: RunCounts]) {
    print("\n### \(title)")
    print("| Situation | Designed runs | Converted | TD | Pinched front | Inside:outside | Sneak wins/runs | Handoff wins/runs | Keeper wins/runs |")
    print("|---|---:|---:|---:|---:|---:|---:|---:|---:|")
    for name in data.keys.sorted() { print(data[name]!.tableRow(name)) }
}
printTable("Natural game situations", calendar)
printTable("Same clubs and seeds on the first snap", situations)
print("Non-runs in the controlled cases " + sameDecision.keys.sorted().map { "\($0) \(sameDecision[$0]!)" }.joined(separator: ", "))
