import XCTest
@testable import PersonnelCore

final class ReceptionPursuitTests: XCTestCase {
    func testOnlyASecondDefenderWhoReachesTheHeldReceiverChangesTheFinish() throws {
        let clubs = Career(seed: 64513).clubs
        var assisted = Set<String>(), sawShortening = false, sawSafetyFinishAfterMiss = false
        for gameIndex in 0..<40 {
            let home = gameIndex % 32, away = (home + 1 + gameIndex / 32) % 32
            var game = try FootballGame(home: clubs[home], away: clubs[away], seed: 73000 + UInt64(gameIndex))
            game.observePass = { _, _, matchup, seed in
                guard matchup.screen == nil else { return }
                var withoutSupport = matchup
                withoutSupport.catchSupport = nil
                var together: TackleCredit?, alone: TackleCredit?
                let played = Passing.resolve(matchup, seed: seed) { together = $0 }
                let control = Passing.resolve(withoutSupport, seed: seed) { alone = $0 }
                XCTAssertEqual(played.result, control.result)
                XCTAssertEqual(played.target, control.target)
                XCTAssertEqual(played.targetAirYards, control.targetAirYards)
                XCTAssertEqual(played.catchPointDefenderID, control.catchPointDefenderID)
                XCTAssertEqual(played.secondRead, control.secondRead)
                XCTAssertEqual(played.catchPursuit, control.catchPursuit)
                guard let assist = together?.assistID else {
                    XCTAssertEqual(played, control)
                    XCTAssertEqual(together, alone)
                    if played.catchPursuit?.supportTacklerID == alone?.playerID, played.catchPursuit?.beatenDefenderID != nil,
                       alone != nil { sawSafetyFinishAfterMiss = true }
                    return
                }
                XCTAssertEqual(played.result, .caught)
                XCTAssertNil(played.catchPursuit?.beatenDefenderID)
                XCTAssertEqual(together?.playerID, alone?.playerID)
                XCTAssertNotEqual(assist, together?.playerID)
                XCTAssertLessThanOrEqual(played.yards, control.yards)
                if played.yards < control.yards { sawShortening = true }
                let hook = matchup.catchSupport?.pursuers.contains { $0.defender.id == assist } == true
                if hook, let duties = matchup.duties {
                    let occupied = [duties.short.id, duties.deep.id, duties.outlet.id, matchup.secondRoute?.defender.id,
                                    matchup.blitz?.rusher.id, duties.rotatingID, matchup.bracket?.safety.id].compactMap { $0 }
                    XCTAssertFalse(occupied.contains(assist))
                }
                assisted.insert(hook ? "hook" : "safety")
            }
            let record = game.finish()
            for play in record.events where play.kind == .completion && play.tackle?.assistID != nil {
                let credit = try XCTUnwrap(play.tackle)
                XCTAssertTrue(play.tackleEligible)
                XCTAssertTrue(play.defensiveUnit.contains(credit.playerID))
                XCTAssertTrue(play.defensiveUnit.contains(try XCTUnwrap(credit.assistID)))
                let chart = play.film(name: { String($0) }).chart
                let facts = chart.filter { $0.label == "Tackle" }
                XCTAssertEqual(facts.first?.value, "\(credit.playerID) · assist \(try XCTUnwrap(credit.assistID))")
                XCTAssertEqual(facts.count, 1)
                XCTAssertFalse(chart.contains { $0.label == "Tackle assist" })
            }
        }
        XCTAssertEqual(assisted, ["hook", "safety"])
        XCTAssertTrue(sawShortening)
        XCTAssertTrue(sawSafetyFinishAfterMiss)
    }
}
