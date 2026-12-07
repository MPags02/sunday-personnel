import Foundation
import XCTest

#if KICK_FOUL_CANDIDATE
if ProcessInfo.processInfo.environment["KICK_FOUL_TESTS"] == "1" {
    XCTMain([
        testCase([
            ("holding accounts for the foul spot", KickReturnFoulTests.testHoldingWipesOutTheRunBeyondTheBlockAndUsesHalfTheDistance),
            ("coverage fouls preserve return credit", KickReturnFoulTests.testCoveragePersonalFoulPreservesReturnCreditAndUsesHalfTheDistance),
            ("placekick fouls respect half distance", KickReturnFoulTests.testPlacekickFoulsMoveTheSnapAndRespectHalfDistance),
            ("punt accounting preserves gross and net statistics", KickReturnFoulTests.testPuntFieldPositionUsesTheEnforcedSpotAndNetUsesCreditedYards)
        ]),
        testCase([("kick and game accounting", FootballGameTests.testFullGameAccountingAndClockAcrossSeasons)]),
        testCase([("punt coverage credits on legal returns", PuntPursuitTests.testEveryReturnEndsWithACoverageTacklerTheSidelineOrATouchdown)])
    ])
}
#endif

var games = 0
var flags: [String: Int] = [:]
var count: [String: Int] = [:], totalSpot: [String: Int] = [:]
for careerSeed in [64_511, 64_512, 70_001, 70_003] {
    let clubs = Career(seed: UInt64(careerSeed)).clubs
    for offset in 1...76 {
        let home = clubs[offset % 32], away = clubs[(offset + 11) % 32]
        var simulator = try FootballGame(home: home, away: away, seed: UInt64(careerSeed + offset),
                                         roof: StadiumRoof.of(club: home.id))
        let book = simulator.finish()
        games += 1
        for event in book.events {
            #if KICK_FOUL_CANDIDATE
            if let flag = event.kickReturnFoul {
                flags[flag.kind.rawValue, default: 0] += 1
                let onOffensiveUnit = event.kind == .kickoff ? flag.kind.receivingTeamFouled : !flag.kind.receivingTeamFouled
                let unit = onOffensiveUnit ? event.offensiveUnit : event.defensiveUnit
                precondition(unit.contains(flag.offenderID) && event.points(for: home.id) == 0 && event.points(for: away.id) == 0)
            }
            if let flag = event.kickSnapFoul {
                flags[flag.kind.rawValue, default: 0] += 1
                flags[event.extraPointKickerID == nil ? "field goal flags" : "extra point flags", default: 0] += 1
            }
            #endif
            let spot: Int?
            if event.kind == .punt, event.puntChart?.muff?.lost != true, event.contactFumble?.lost != true, event.points == 0 {
                spot = event.puntFieldPosition?.receivingSpot
            } else if event.kind == .kickoff, event.onside == nil, event.points == 0 {
                #if KICK_FOUL_CANDIDATE
                spot = event.kickReturnFoul?.enforcedSpot ?? event.spot + event.yards
                #else
                spot = event.spot + event.yards
                #endif
            } else { spot = nil }
            if let spot {
                count[event.kind.rawValue, default: 0] += 1
                totalSpot[event.kind.rawValue, default: 0] += spot
            }
        }
    }
}
precondition(games == 304)
let accepted = ["holding", "blockInBack", "faceMask", "unnecessaryRoughness", "falseStart", "neutralZoneInfraction"]
    .reduce(0) { $0 + flags[$1, default: 0] }
precondition(count["kickoff", default: 0] > 0 && count["punt", default: 0] > 0)
print("Games: \(games); accepted kick fouls: \(accepted); flags per team-game: \(Double(accepted) / Double(2 * games))")
for kind in flags.keys.sorted() { print("\(kind): \(flags[kind, default: 0])") }
for kind in count.keys.sorted() {
    print("\(kind): \(count[kind, default: 0]) starts; average starting yard: \(Double(totalSpot[kind, default: 0]) / Double(count[kind, default: 0]))")
}
#if KICK_FOUL_CANDIDATE
precondition(accepted > 0 && flags["field goal flags", default: 0] > 0 && flags["extra point flags", default: 0] > 0)
#endif
