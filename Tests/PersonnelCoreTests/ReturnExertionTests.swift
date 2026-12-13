import XCTest
@testable import PersonnelCore

final class ReturnExertionTests: XCTestCase {
    func testBothLiveReturnTypesChargeActualRunnerAndDeadKicksChargeNoBallCarrier() throws {
        let teams = Career(seed: 111_428).clubs
        var found = Set<String>()
        var shortWork = [Int: Double](), longWork = [Int: Double]()
        for seed in UInt64(1)...48 {
            var game = try FootballGame(home: teams[0], away: teams[1], seed: seed)
            while !game.record.final {
                let before = game.wear
                guard let play = game.advance(), play.kind == .kickoff || play.kind == .punt else { continue }
                if play.quarter == 2 || play.quarter == 4 {
                    // Halftime and the opening of overtime clear both teams' accumulated work.
                    var continuation = game
                    if let next = continuation.advance(), next.quarter != play.quarter {
                        XCTAssertTrue(game.wear.isEmpty)
                        continue
                    }
                }
                if let runner = play.returnerID, let yards = play.returnYards,
                   play.puntChart?.muff == nil || (play.puntChart?.muff?.advance ?? 0) > 0 {
                    let increase = game.wear[runner, default: 0] - before[runner, default: 0]
                    XCTAssertGreaterThan(increase, 0)
                    var otherPlayers = game.wear
                    if let previous = before[runner] { otherPlayers[runner] = previous }
                    else { otherPlayers.removeValue(forKey: runner) }
                    XCTAssertEqual(otherPlayers, before)
                    found.insert(play.kind == .kickoff ? "KR" : "PR")
                    // A flag credits fewer yards than the runner covered, so compare only returns that stood.
                    if play.kickReturnFoul == nil {
                        if yards < 15 { shortWork[runner] = max(shortWork[runner, default: 0], increase) }
                        if yards >= 40 { longWork[runner] = min(longWork[runner, default: 2], increase) }
                    }
                } else {
                    XCTAssertEqual(game.wear, before)
                    if play.puntFairCatch != nil { found.insert("fair") }
                    if play.kickoffPlacement?.finish == .deepTouchback { found.insert("touchback") }
                }
            }
        }
        XCTAssertEqual(found, ["KR", "PR", "fair", "touchback"])
        let comparable = Set(shortWork.keys).intersection(longWork.keys)
        XCTAssertFalse(comparable.isEmpty)
        for id in comparable { XCTAssertGreaterThan(longWork[id]!, shortWork[id]!) }
    }
}
