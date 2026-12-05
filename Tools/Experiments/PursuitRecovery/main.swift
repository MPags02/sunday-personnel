import Foundation
import XCTest

#if RECOVERY_CANDIDATE
if ProcessInfo.processInfo.environment["PURSUIT_TESTS"] == "1" {
    XCTMain([
        testCase([
            ("independent breakaway pursuit and second-effort stops", BreakawayPursuitTests.testAnIndependentDefenderCanEndABreakawayAfterHeShedsTheOutsideBlock),
            ("open-run credit and old film", BreakawayPursuitTests.testAFilingDistinguishesAForcedBoundaryFromAFreeExitAndAnEarlierMiss)
        ]),
        testCase([
            ("the charted interception return reconciles", FieldInterceptionReturnTests.testFieldReturnsStartAtTheCatchAndEndWithAnActualPursuerTheSidelineOrAScore),
            ("receiver leverage still matters", FieldInterceptionReturnTests.testTheReceiversSpotAndStrideAtThePickDecideTheReturn),
            ("a fast receiver makes the only stop after a miss", FieldInterceptionReturnTests.testAFastReceiverCanMissAndRecoverForTheOnlyStopOnAnInterception),
            ("a missed chaser must wait and reach again", FieldInterceptionReturnTests.testAChaserHasToGatherAndReachAgainAfterMissing),
            ("interceptor and pursuer speed still matter", FieldInterceptionReturnTests.testTheInterceptorsSpeedAndThePursuersSpeedChangeTheSameReturn)
        ]),
        testCase([
            ("the coverage player or punter can stop the return", PuntPursuitTests.testNextCoverPlayerOrPunterCanFinishTheReturnBeforeTheSidelineOrGoal),
            ("a fast gunner can catch the runner again", PuntPursuitTests.testAQuickGunnerCanRecoverAndCatchTheRunnerBeforeTheNextStop),
            ("punt tackles, film, saves and statistics reconcile", PuntPursuitTests.testEveryReturnEndsWithACoverageTacklerTheSidelineOrATouchdown)
        ]),
        testCase([
            ("tackle pressure matches the existing reference", TacklePressureReferenceTests.testTacklesMatchTheFirstPressureReferenceOnComparableCalls)
        ]),
        testCase([
            ("unblocked pressure matches the existing reference", UnblockedRushReferenceTests.testUnblockedRushersMeetTheirOwnFirstPressureExpectation),
            ("three-step pressure matches the existing reference", UnblockedRushReferenceTests.testThreeStepDropsMeetTheirOwnFirstPressureRate)
        ])
    ])
}
#else
if ProcessInfo.processInfo.environment["PURSUIT_TESTS"] == "1" {
    XCTMain([testCase([
        ("baseline breakaway pursuit and forced cuts", BreakawayPursuitTests.testAnIndependentDefenderCanEndABreakawayAfterHeShedsTheOutsideBlock)
    ])])
}
#endif

enum PursuitAudit {
    static var firstInterceptionMiss: Int?
    static var firstPuntMiss: Int?
}

struct Sample {
    var yards: [Int] = []
    var afterMiss: [Int] = []
    var touchdowns = 0
    var recovered = 0

    mutating func record(_ gain: Int, miss: Int?, touchdown: Bool, recoveredToTackle: Bool) {
        yards.append(gain)
        if let miss { afterMiss.append(max(0, gain - miss)) }
        if touchdown { touchdowns += 1 }
        if recoveredToTackle { recovered += 1 }
    }

    func printSummary(_ name: String) {
        let ordered = yards.sorted()
        let p90 = ordered.isEmpty ? 0 : ordered[Int(Double(ordered.count - 1) * 0.90)]
        func mean(_ values: [Int]) -> Double { Double(values.reduce(0, +)) / Double(max(1, values.count)) }
        print("\(name): \(yards.count); mean \(mean(yards)); p90 \(p90); 20+ yd \(yards.filter { $0 >= 20 }.count); 40+ yd \(yards.filter { $0 >= 40 }.count); TDs \(touchdowns)")
        print("\(name) after first missed tackle: \(afterMiss.count); mean \(mean(afterMiss)); recovered tacklers \(recovered)")
    }
}

var games = 0, interceptions = Sample(), punts = Sample(), scrimmage = Sample(), kickoffs = Sample()
for seed in [64_511, 70_001, 70_002, 70_003, 70_004, 70_005] {
    let clubs = Career(seed: UInt64(seed)).clubs
    for offset in 1...272 {
        var game = try FootballGame(home: clubs[offset % 32], away: clubs[(offset + 11) % 32], seed: UInt64(seed + offset))
        while !game.record.final {
            PursuitAudit.firstInterceptionMiss = nil
            PursuitAudit.firstPuntMiss = nil
            guard let event = game.advance() else { continue }
            var recovered = false
            #if RECOVERY_CANDIDATE
            recovered = event.interceptionRun?.recoveredToTackle == true
                || event.puntChart?.pursuit?.recoveredToTackle == true
                || event.runRead?.openStop?.recoveredToTackle == true
            #endif
            if event.kind == .interception, let yards = event.returnYards, let pick = event.interceptionRun,
               pick.finish != .touchback, pick.finish != .momentum {
                if recovered { precondition(pick.pursuerID != nil && PursuitAudit.firstInterceptionMiss != nil) }
                interceptions.record(yards, miss: PursuitAudit.firstInterceptionMiss, touchdown: pick.finish == .touchdown, recoveredToTackle: recovered)
            } else if event.kind == .punt, event.puntChart?.muff == nil, let yards = event.returnYards {
                let miss = event.puntChart?.pursuit == nil ? nil : PursuitAudit.firstPuntMiss
                if recovered { precondition(event.puntChart?.pursuit?.tacklerID != nil && miss != nil) }
                punts.record(yards, miss: miss, touchdown: event.points >= 6 && event.contactFumble == nil, recoveredToTackle: recovered)
            } else if event.kind == .run {
                let miss = event.firstRunContact.flatMap { $0.escaped ? $0.yardsFromLine : nil }
                if recovered { precondition(event.runRead?.openStop?.defenderID != nil && miss != nil) }
                scrimmage.record(event.yards, miss: miss, touchdown: event.points >= 6, recoveredToTackle: recovered)
            } else if event.kind == .kickoff, let yards = event.returnYards {
                kickoffs.record(yards, miss: nil, touchdown: event.points >= 6 && event.contactFumble == nil, recoveredToTackle: false)
            }
        }
        games += 1
    }
}
print("Matched games: \(games)")
interceptions.printSummary("Interception returns")
punts.printSummary("Punt returns")
scrimmage.printSummary("Scrimmage runs")
kickoffs.printSummary("Kickoff returns")
