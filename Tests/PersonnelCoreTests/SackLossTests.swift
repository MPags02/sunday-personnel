import XCTest
@testable import PersonnelCore

final class SackLossTests: XCTestCase {
    private func sack(_ yards: Int, rusher: Int?) -> PlayEvent {
        var play = PlayEvent(id: 1, quarter: 2, seconds: 89, offenseID: 1, down: 3, toGo: 8, spot: 50, kind: .sack, yards: yards)
        play.offensiveUnit = Array(10...20)
        play.defensiveUnit = Array(100...110)
        play.passerID = 10
        play.rusherID = rusher
        play.defenderID = rusher
        return play
    }

    private func throwsAndSacks() -> GameRecord {
        var game = GameRecord(homeID: 1, awayID: 2)
        var pass = PlayEvent(id: 1, quarter: 1, seconds: 800, offenseID: 1, down: 1, toGo: 10, spot: 30, kind: .completion, yards: 12)
        pass.offensiveUnit = Array(10...20)
        pass.defensiveUnit = Array(100...110)
        pass.passerID = 10
        pass.targetID = 11
        game.append(pass)
        // A zero-yard sack, a short one and a long one with no individually credited defender.
        for (yards, rusher) in [(0, 100), (-1, 101), (-15, nil)] { game.append(sack(yards, rusher: rusher)) }
        return game
    }

    func testFiledSackLossFollowsTheGameIntoTheWeekAndCareer() throws {
        let game = throwsAndSacks()
        let qb = try XCTUnwrap(game.players[10])
        XCTAssertEqual(qb.sacksTaken, 3)
        XCTAssertEqual(qb.sackLoss, SackLoss(count: 3, yards: 16))
        XCTAssertEqual([qb.attempts, qb.passYards, qb.rushYards], [1, 12, 0])
        XCTAssertEqual(game.through(2).players[10]?.sackLoss, SackLoss(count: 1, yards: 0))

        let fixture = Fixture(id: 1, week: 2, home: 1, away: 2)
        let weekly = try XCTUnwrap(LeagueGameStats(game, year: 2030, fixture: fixture, homeRoster: Set(10...20)))
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        let serialized = try encoder.encode(weekly)
        var stored = try PropertyListDecoder().decode(LeagueGameStats.self, from: serialized)
        let measured = stored.quarterbackWork()
        XCTAssertEqual(stored.memoizedQuarterbackWork(), measured)
        XCTAssertEqual(stored.memoizedQuarterbackWork(), measured)
        let before = try PropertyListSerialization.propertyList(from: serialized, format: nil)
        let after = try PropertyListSerialization.propertyList(from: encoder.encode(stored), format: nil)
        XCTAssertEqual(try XCTUnwrap(before as? NSDictionary), try XCTUnwrap(after as? NSDictionary))
        let work = try XCTUnwrap(measured.first { $0.club == 1 })
        // The uncredited sack still counts as a play and its 15 yards are charged.
        XCTAssertEqual(work.plays, 4)
        XCTAssertEqual(work.yards, 12 - 16)

        var career = PlayerLine()
        career.sacksTaken = 2
        career.add(qb)
        XCTAssertEqual(career.sacksTaken, 5)
        XCTAssertEqual(career.sackLoss, SackLoss(count: 3, yards: 16))
        // Two older sacks were never measured and keep the six-yard estimate.
        XCTAssertEqual(career.sackLoss?.evaluationYards(sacks: Double(career.sacksTaken)), 28)
        XCTAssertEqual(try PropertyListDecoder().decode(PlayerLine.self, from: PropertyListEncoder().encode(career)), career)
    }

    func testOlderBooksWithoutSackLossKeepTheEstimate() throws {
        var game = throwsAndSacks()
        let object = try PropertyListSerialization.propertyList(from: PropertyListEncoder().encode(try XCTUnwrap(game.players[10])), format: nil)
        var old = try XCTUnwrap(object as? [String: Any])
        old.removeValue(forKey: "sackLoss")
        let data = try PropertyListSerialization.data(fromPropertyList: old, format: .binary, options: 0)
        let line = try PropertyListDecoder().decode(PlayerLine.self, from: data)
        XCTAssertNil(line.sackLoss)
        XCTAssertEqual(line.sacksTaken, 3)
        game.players[10] = line

        let fixture = Fixture(id: 1, week: 2, home: 1, away: 2)
        let weekly = try XCTUnwrap(LeagueGameStats(game, year: 2030, fixture: fixture, homeRoster: Set(10...20)))
        let work = try XCTUnwrap(weekly.quarterbackWork().first { $0.club == 1 })
        // Unknown yardage stays on the credited sacks and the old six-yard scale.
        XCTAssertEqual(work.plays, 3)
        XCTAssertEqual(work.yards, 12 - 12)
        var career = PlayerLine()
        career.add(line)
        XCTAssertNil(career.sackLoss)
    }

    func testQuarterbackValueChargesTheYardsActuallyLost() {
        let team = Career(seed: 39057).clubs[0]
        let passer = Athlete(id: 990001, name: "Pocket passer", position: .qb, age: 27,
                             skills: Skills(power: 80, speed: 70, technique: 82, awareness: 80, hands: 62, stamina: 82),
                             style: Tendencies(vertical: 0.5, risk: 0.5, patience: 0.5))
        func value(_ loss: SackLoss?) -> Int {
            var line = PlayerLine()
            line.snaps = 810
            line.attempts = 400
            line.passYards = 2_800
            line.sacksTaken = 30
            line.interceptions = 11
            line.sackLoss = loss
            return Evaluation.value(passer, to: team, line: line, cap: LeagueMarket.standardCap).estimate
        }
        let unmeasured = value(nil)
        XCTAssertEqual(value(SackLoss(count: 30, yards: 180)), unmeasured)
        XCTAssertGreaterThan(value(SackLoss(count: 30, yards: 60)), unmeasured)
        XCTAssertLessThan(value(SackLoss(count: 30, yards: 360)), unmeasured)
        // Half the sacks measured: the other half keeps the estimate.
        XCTAssertEqual(value(SackLoss(count: 15, yards: 90)), unmeasured)
    }
}
