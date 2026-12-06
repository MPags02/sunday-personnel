import XCTest
@testable import PersonnelCore

final class FourthDownHoldingTests: XCTestCase {
    func testDefenseKeepsTheFourthDownStopOrAcceptsToEraseTheConversion() throws {
        let clubs = Career(seed: 75211).clubs
        let home = clubs[3], away = clubs[4]
        var running = home
        running.plan.offense = .zone
        var passes = 0, otherStops = 0, accepted = 0, deadBall = 0, grounding = 0
        for n in 0..<2_400 {
            let short = n.isMultiple(of: 2)
            var game = try FootballGame(home: short ? running : home, away: away, seed: UInt64(72000 + n),
                fourthQuarterSeconds: 66, homeDriveAt: 66, homeTimeouts: 1,
                homeDeficit: 7, homeDown: 4, yardsToGo: short ? 2 : 9)
            let play = try XCTUnwrap(game.advance())
            if let blocker = play.declinedHoldingOn {
                XCTAssertTrue(play.offensiveUnit.contains(blocker))
                XCTAssertLessThan(play.yards, play.toGo)
                XCTAssertNil(BoxStat.penalties.contribution(play, for: home.id))
                XCTAssertNil(BoxStat.turnovers.contribution(play, for: home.id))
                XCTAssertTrue(play.detail.contains("Turnover on downs"))
                XCTAssertTrue(play.film(name: String.init).chart.contains { $0.label == "Penalty declined" && $0.value.contains(String(blocker)) })
                let restored = try JSONDecoder().decode(PlayEvent.self, from: JSONEncoder().encode(play))
                XCTAssertEqual(restored, play)
                if play.kind == .incompletion || play.kind == .completion {
                    let passer = try XCTUnwrap(play.passerID)
                    XCTAssertEqual(game.record.players[passer]?.attempts, 1)
                    passes += 1
                } else {
                    XCTAssertTrue([.run, .sack, .scramble].contains(play.kind))
                    otherStops += 1
                }
                let next = try XCTUnwrap(game.advance())
                XCTAssertEqual(next.offenseID, away.id)
                XCTAssertEqual(next.spot, 100 - play.spot - play.yards)
                XCTAssertEqual(next.down, 1)
            } else if play.kind == .offensivePenalty {
                let next = try XCTUnwrap(game.advance())
                XCTAssertEqual(BoxStat.penalties.contribution(play, for: home.id), 1)
                XCTAssertNil(play.passerID)
                XCTAssertNil(play.carrierID)
                if play.offensivePassFoul?.kind == .grounding {
                    XCTAssertEqual(next.offenseID, away.id)
                    XCTAssertEqual(next.down, 1)
                    XCTAssertEqual(next.spot, 100 - play.spot - play.yards)
                    grounding += 1
                } else {
                    XCTAssertEqual(next.offenseID, home.id)
                    XCTAssertEqual(next.down, 4)
                    XCTAssertEqual(next.toGo, play.toGo - play.yards)
                    if play.offensiveHolding != nil { accepted += 1 }
                    if play.offensiveHolding == nil && play.offensivePassFoul == nil { deadBall += 1 }
                }
            }
            if n >= 1_199, passes > 0, otherStops > 0, accepted > 0, deadBall > 0, grounding > 0 { break }
        }
        XCTAssertGreaterThan(passes, 0)
        XCTAssertGreaterThan(otherStops, 0)
        XCTAssertGreaterThan(accepted, 0)
        XCTAssertGreaterThan(deadBall, 0)
        XCTAssertGreaterThan(grounding, 0)
    }

    func testUnchartedOlderIncompletePassKeepsItsResultAndFilm() throws {
        let play = PlayEvent(id: 7, quarter: 4, seconds: 28, offenseID: 3, down: 4,
                             toGo: 4, spot: 71, kind: .incompletion, yards: 0)
        let data = try JSONEncoder().encode(play)
        XCTAssertFalse(String(decoding: data, as: UTF8.self).contains("declinedHoldingOn"))
        let restored = try JSONDecoder().decode(PlayEvent.self, from: data)
        XCTAssertNil(restored.declinedHoldingOn)
        XCTAssertFalse(restored.film(name: String.init).chart.contains { $0.label == "Penalty declined" })
    }
}
