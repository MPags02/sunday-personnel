import XCTest
@testable import PersonnelCore

final class DefensiveFoulTests: XCTestCase {
    func testCoverageFoulsReachTheRoutesAwayFromTheReads() throws {
        let teams = Career(seed: 338_340).clubs
        let home = teams[3], away = teams[20]
        let players = (home.players + away.players).reduce(into: [Int: Athlete]()) { $0[$1.id] = $1 }
        var game = try FootballGame(home: home, away: away, seed: 11)
        let passes = game.finish().events.filter { $0.pass != nil && [.completion, .incompletion].contains($0.kind) }
        XCTAssertGreaterThan(passes.count, 30)
        var onRead = 0, away_ = 0
        for play in passes {
            let offense = play.offensiveUnit.compactMap { players[$0] }, defense = play.defensiveUnit.compactMap { players[$0] }
            let reads = Set([play.firstReadID, play.pass?.secondRead?.receiverID,
                             play.pass?.target == .outlet ? play.targetID : nil].compactMap { $0 })
            for seed in UInt64(1)...1_500 {
                guard let foul = DefensiveFoul.resolve(on: play, offense: offense, defense: defense, seed: seed),
                      foul.kind != .roughingThePasser, let fouled = foul.opponentID.flatMap({ players[$0] }),
                      let offender = players[foul.playerID] else { continue }
                XCTAssertTrue(play.defensiveUnit.contains(offender.id))
                XCTAssertTrue(play.offensiveUnit.contains(fouled.id))
                // A receiver who caught the ball was not held through the catch.
                if play.kind == .completion { XCTAssertNotEqual(fouled.id, play.targetID) }
                if reads.contains(fouled.id) {
                    onRead += 1
                } else {
                    away_ += 1
                    XCTAssertTrue([.wr, .te].contains(fouled.position))
                    XCTAssertTrue([.cb, .s, .lb].contains(offender.position))
                    XCTAssertNotEqual(offender.id, play.coverID)
                }
            }
        }
        XCTAssertGreaterThan(onRead, 0)
        XCTAssertGreaterThan(away_, 0)
        // The quarterback's reads still draw most of the flags: officials follow the ball.
        XCTAssertGreaterThan(onRead, away_ / 2)
    }

    func testAnAcceptedCoverageFoulIsFiveYardsAndAFirstDown() throws {
        let teams = Career(seed: 338_341).clubs
        var accepted = 0
        for seed in UInt64(1)...200 where accepted < 8 {
            var game = try FootballGame(home: teams[Int(seed) % 16], away: teams[16 + Int(seed) % 16], seed: seed)
            for play in game.finish().events {
                guard let foul = play.defensiveFoul, foul.kind != .roughingThePasser, !foul.declined else { continue }
                accepted += 1
                XCTAssertEqual(play.kind, .defensivePenalty)
                XCTAssertTrue(play.firstDown)
                XCTAssertTrue((0...5).contains(play.yards))
                XCTAssertTrue(play.defensiveUnit.contains(foul.playerID))
            }
        }
        XCTAssertGreaterThanOrEqual(accepted, 8)
    }
}
