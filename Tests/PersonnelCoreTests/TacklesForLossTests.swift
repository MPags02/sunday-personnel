import Foundation
import XCTest
@testable import PersonnelCore

final class TacklesForLossTests: XCTestCase {
    func testPrimaryLossOnRushOrCatchAndExcludedTerminalOutcomes() throws {
        var play = PlayEvent(id: 1, quarter: 2, seconds: 120, offenseID: 0, down: 2, toGo: 3,
                             spot: 41, kind: .run, yards: -2)
        play.defensiveUnit = [34, 35]
        play.tackle = TackleCredit(playerID: 34, assistID: 35)
        var book = GameRecord(homeID: 0, awayID: 1)
        book.append(play)
        play.kind = .completion
        book.append(play)
        XCTAssertEqual(book.players[34]?.lossTackles?.rushes, 1)
        XCTAssertEqual(book.players[34]?.lossTackles?.catches, 1)
        XCTAssertEqual(book.players[35]?.lossTackles?.total ?? 0, 0)
        for kind in [PlayKind.fumble, .kneel, .incompletion, .interception, .offensivePenalty, .defensivePenalty, .punt] {
            play.kind = kind
            XCTAssertNil(play.tacklerForLoss)
        }
        play.kind = .scramble
        XCTAssertEqual(play.tacklerForLoss, 34)
        play.ranOutOfBounds = true
        XCTAssertNil(play.tacklerForLoss)
        play.ranOutOfBounds = nil
        play.yards = 0
        XCTAssertNil(play.tacklerForLoss)
        play.yards = -1
        play.tackle = nil
        XCTAssertNil(play.tacklerForLoss)
        play.tackle = TackleCredit(playerID: 99)
        XCTAssertNil(play.tacklerForLoss)
    }

    func testGameAndArchiveMatchAndOnlyTheSoleSackerGetsALossAtTheGoalPlane() throws {
        let clubs = Career(seed: 64513).clubs
        var foundShared = false, foundSafety = false
        // Check sixteen games, then keep going until a shared sack and a sole sack have both appeared.
        for index in 0..<96 where index < 16 || !(foundShared && foundSafety) {
            var sim = try FootballGame(home: clubs[index % 24], away: clubs[index % 24 + 8], seed: UInt64(76243 + index))
            let book = sim.finish()
            let fixture = Fixture(id: index, week: 1, home: book.homeID, away: book.awayID)
            let saved = try XCTUnwrap(LeagueGameStats(book, year: 2026, fixture: fixture, homeRoster: Set(clubs[index % 24].players.map(\.id))))
            let archived = try PropertyListDecoder().decode(LeagueGameStats.self, from: PropertyListEncoder().encode(saved))
            var expected: [Int: Int] = [:]
            for play in book.events {
                if let id = play.tacklerForLoss { expected[id, default: 0] += 1 }
                guard play.kind == .sack, let finish = play.pass?.sackFinish else { continue }
                if finish.sharedID != nil {
                    XCTAssertNil(play.tacklerForLoss)
                    foundShared = true
                } else if !foundSafety && play.contactFumble == nil {
                    // A strip sack keeps its tackle credit into the end zone, so the goal-plane check needs a clean sole sack.
                    var safety = play
                    safety.spot = 3
                    safety.yards = -3
                    safety.points = 2
                    safety.scoringTeam = book.homeID == safety.offenseID ? book.awayID : book.homeID
                    safety.finishTackleChart()
                    XCTAssertNil(safety.tackle)
                    XCTAssertEqual(safety.tacklerForLoss, finish.firstID)
                    safety.yards = -2
                    XCTAssertNil(safety.tacklerForLoss)
                    foundSafety = true
                }
            }
            XCTAssertEqual(book.players.compactMapValues { line in line.lossTackles.flatMap { $0.total > 0 ? $0.total : nil } }, expected)
            for (id, total) in expected {
                XCTAssertEqual(archived.contribution(for: id, stat: .tacklesForLoss, position: nil)?.value, Double(total))
                let line = try XCTUnwrap(book.players[id])
                let fact = try XCTUnwrap(line.lossTackles?.summary)
                XCTAssertTrue(line.supportingFacts(at: .lb).contains("Tackles for loss · " + fact))
                let rows = archived.contribution(for: id, stat: nil, position: nil)?.gameFacts(for: nil)
                XCTAssertTrue(rows?.contains { $0.label == "Tackles for loss" && $0.value == fact } == true)
            }
        }
        XCTAssertTrue(foundShared)
        XCTAssertTrue(foundSafety)
    }

    func testOlderSamplesRemainUnchartedInEitherMergeOrder() throws {
        var old = PlayerLine()
        old.snaps = 18
        old.recordTackle(.solo)
        let decoded = try PropertyListDecoder().decode(PlayerLine.self, from: PropertyListEncoder().encode(old))
        XCTAssertNil(decoded.lossTackles)
        var modern = PlayerLine()
        modern.snaps = 20
        modern.lossTackles = LossTackles(rushes: 2)
        var former = old, latter = modern
        former.add(modern)
        latter.add(old)
        XCTAssertEqual(former.lossTackles, latter.lossTackles)
        XCTAssertEqual(latter.lossTackles?.complete, false)
        XCTAssertEqual(latter.lossTackles?.total, 2)
        var offense = old
        offense.schemeSnaps = ["offense/Quick game": 18]
        var twoWay = offense
        twoWay.add(modern)
        XCTAssertEqual(twoWay.lossTackles?.complete, true)

        var book = GameRecord(homeID: 0, awayID: 1)
        book.players[44] = old
        let dated = try XCTUnwrap(LeagueGameStats(book, year: 2026, fixture: Fixture(id: 4, week: 1, home: 0, away: 1), homeRoster: [44]))
        XCTAssertNotNil(dated.contribution(for: 44, stat: nil, position: .lb))
        XCTAssertNil(dated.contribution(for: 44, stat: .tacklesForLoss, position: .lb))
    }
}
