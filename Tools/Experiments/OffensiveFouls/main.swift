import Foundation
import XCTest

#if OFFENSIVE_FOUL_CANDIDATE
if ProcessInfo.processInfo.environment["OFFENSIVE_FOUL_TESTS"] == "1" {
    XCTMain([
        testCase([
            ("a push-off needs a reachable marker", OffensivePassFoulTests.testOffensiveInterferenceNeedsAReachableMarkerBeyondOneYard),
            ("the lineman is judged at release", OffensivePassFoulTests.testLinemanIsJudgedAtTheThrowAndMarksThePreviousSpot),
            ("a rushed discard observes outlet and spot", OffensivePassFoulTests.testGroundingNeedsNoOutletAndEnforcesTheActualThrowSpotOrSafety),
            ("live flags reconcile spot, down, film and reload", OffensivePassFoulTests.testLivePassPenaltiesReplayOrConsumeTheDownAndSurviveReload)
        ]),
        testCase([
            ("real holding matchups survive film and reload", OffensiveHoldingTests.testNamedFlagsReferencePlayersOnOppositeUnitsAndSurviveFilmAndReload),
            ("only an engaged lineman can hold", OffensiveHoldingTests.testHelperMustEngageAndFreeRusherCannotSupplyACulprit),
            ("legacy holding detail survives reload", OffensiveHoldingTests.testUnknownEngagementAndLegacyPenaltyKeepTheirActualInformation)
        ]),
        testCase([
            ("defense accepts or keeps its existing fourth-down stop", FourthDownHoldingTests.testDefenseKeepsTheFourthDownStopOrAcceptsToEraseTheConversion)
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
#endif

var games = 0, acceptedHolding = 0, unattributedHolding = 0
var holds: [String: Int] = [:], passed: [String: Int] = [:], declined: [String: Int] = [:]
var acceptedGroundingsOnFourth = 0, groundingSafeties = 0
var defensiveFlags: [String: Int] = [:], declinedDefensiveFlags: [String: Int] = [:]
for seed in [64_511, 70_001, 70_002, 70_003, 70_004, 70_005] {
    let clubs = Career(seed: UInt64(seed)).clubs
    for offset in 1...68 {
        let home = clubs[offset % 32], away = clubs[(offset + 11) % 32]
        let roster = Dictionary(uniqueKeysWithValues: (home.players + away.players).map { ($0.id, $0.position.rawValue) })
        var simulator = try FootballGame(home: home, away: away, seed: UInt64(seed + offset))
        let events = simulator.finish().events
        games += 1
        for play in events {
            if let call = play.defensiveFoul {
                let kind = call.kind.rawValue
                let label = call.declined ? "Penalty declined" : "Flag"
                let film = play.film(name: String.init)
                guard film.chart.contains(where: { $0.label == label && $0.value.contains(kind) }) else {
                    fatalError("Missing defensive foul from film for game seed \(seed + offset), play \(play.id)")
                }
                if call.declined {
                    declinedDefensiveFlags[kind, default: 0] += 1
                } else {
                    guard play.kind == .defensivePenalty, play.firstDown, play.pass == nil else {
                        fatalError("Defensive foul did not nullify the original pass for game seed \(seed + offset), play \(play.id)")
                    }
                    defensiveFlags[kind, default: 0] += 1
                }
            }
            if let call = play.offensiveHolding, play.kind == .offensivePenalty {
                acceptedHolding += 1
                if let id = call.block?.blockerID, let position = roster[id] { holds[position, default: 0] += 1 }
                else { unattributedHolding += 1 }
            }
            #if OFFENSIVE_FOUL_CANDIDATE
            if let call = play.offensivePassFoul {
                if call.declined { declined[call.kind.rawValue, default: 0] += 1 }
                else {
                    passed[call.kind.rawValue, default: 0] += 1
                    if call.kind == .grounding && play.down == 4 { acceptedGroundingsOnFourth += 1 }
                    if call.kind == .grounding && play.points == 2 { groundingSafeties += 1 }
                }
            }
            #endif
        }
    }
}
let teamGames = Double(2 * games)
print("Games: \(games); accepted holding: \(acceptedHolding); per team-game: \(Double(acceptedHolding) / teamGames); unattributed: \(unattributedHolding)")
for position in holds.keys.sorted() {
    let count = holds[position, default: 0]
    print("Holding \(position): \(count), share of accepted \(Double(count) / Double(acceptedHolding))")
}
for kind in ["interference", "ineligibleDownfield", "grounding"] {
    let count = passed[kind, default: 0], keep = declined[kind, default: 0]
    print("Pass foul \(kind): \(count), per team-game \(Double(count) / teamGames), declined \(keep)")
}
print("Grounding on fourth down: \(acceptedGroundingsOnFourth); grounding safeties: \(groundingSafeties)")
for kind in [DefensiveFoul.Kind.holding, .illegalContact, .roughingThePasser].map(\.rawValue) {
    let accepted = defensiveFlags[kind, default: 0], declined = declinedDefensiveFlags[kind, default: 0]
    print("Defensive \(kind): \(accepted) accepted, \(declined) declined")
}
