import XCTest
@testable import PersonnelCore

/// A second defender who reaches a tackled run at the whistle shares the tackle in the box score (#355).
/// The credit is drawn after the play is settled, so it never changes what happened on the field.
final class RunArrivalAssistTests: XCTestCase {
    private func games(credit: Bool, count: Int = 6) throws -> [GameRecord] {
        let clubs = Career(seed: 64513).clubs
        return try (0..<count).map { index in
            var game = try FootballGame(home: clubs[index * 2], away: clubs[index * 2 + 1], seed: UInt64(9_100 + index))
            game.creditsRunArrivals = credit
            return game.finish()
        }
    }

    func testCreditingAnArrivingDefenderChangesNoPlay() throws {
        let credited = try games(credit: true), plain = try games(credit: false)
        var changed = 0
        for (with, without) in zip(credited, plain) {
            XCTAssertEqual(with.homePoints, without.homePoints)
            XCTAssertEqual(with.awayPoints, without.awayPoints)
            XCTAssertEqual(with.events.count, without.events.count)
            for (a, b) in zip(with.events, without.events) {
                XCTAssertEqual(a.kind, b.kind)
                XCTAssertEqual(a.yards, b.yards)
                XCTAssertEqual(a.carrierID, b.carrierID)
                XCTAssertEqual(a.injuredID, b.injuredID)
                XCTAssertEqual(a.tackle?.playerID, b.tackle?.playerID, "The first tackler stays the same.")
                if a.tackle != b.tackle {
                    changed += 1
                    XCTAssertEqual(a.kind, .run, "Only run stops gain an arriving defender.")
                    XCTAssertNil(b.tackle?.assistID)
                }
            }
        }
        XCTAssertGreaterThan(changed, 0)
    }

    func testRunStopsShareTheTackleAtAnNFLLikeRateAndOnlyWhereTheRunEndedInAPile() throws {
        var tackled = 0, helped = 0, equal = 0
        for record in try games(credit: true, count: 10) {
            for event in record.events where event.kind == .run {
                guard let credit = event.tackle else { continue }
                if let helper = credit.assistID {
                    XCTAssertNotEqual(helper, credit.playerID)
                    XCTAssertTrue(event.defensiveUnit.contains(helper), "The helper was on the field for the defense.")
                    XCTAssertNotEqual(event.ranOutOfBounds, true, "A runner forced out has no pile.")
                }
                guard event.tackleEligible, event.points == 0, event.contactFumble == nil, event.ranOutOfBounds != true
                else { continue }
                tackled += 1
                if credit.assistID != nil { helped += 1 }
                if credit.equal { equal += 1 }
            }
        }
        let share = Double(helped) / Double(max(1, tackled))
        // NFL 2023 play-by-play: 41% of tackled runs had a second defender in on the stop.
        XCTAssertGreaterThan(share, 0.28)
        XCTAssertLessThan(share, 0.55)
        XCTAssertGreaterThan(equal, 0, "Some run stops are two equal assists.")
        XCTAssertLessThan(equal, helped)
    }

    /// A runner caught in the open is usually caught by one pursuer, and the defender who arrives is a defensive back.
    /// Short runs end in piles near the line.
    func testLongRunsEndWithFewerHelpersAndTheHelperComesFromDeeper() {
        XCTAssertLessThan(PlayEvent.runArrivalChance(yards: 25), PlayEvent.runArrivalChance(yards: 12))
        XCTAssertLessThan(PlayEvent.runArrivalChance(yards: 12), PlayEvent.runArrivalChance(yards: 2))
        XCTAssertGreaterThan(PlayEvent.runArrivalWeight(.dt, yards: 1), PlayEvent.runArrivalWeight(.dt, yards: 15))
        XCTAssertGreaterThan(PlayEvent.runArrivalWeight(.s, yards: 15), PlayEvent.runArrivalWeight(.s, yards: 1))
        XCTAssertGreaterThan(PlayEvent.runArrivalWeight(.cb, yards: 15), PlayEvent.runArrivalWeight(.cb, yards: 1))
        for position in [Position.qb, .rb, .wr, .te, .ot, .og, .c, .k, .p] {
            XCTAssertEqual(PlayEvent.runArrivalWeight(position, yards: 5), 0)
        }
    }

    func testEveryCreditedAssistReachesTheBoxScore() throws {
        for record in try games(credit: true, count: 4) {
            var expected: [Int: (solo: Int, with: Int, assists: Int)] = [:]
            for event in record.events where event.kind == .run && event.tackleEligible {
                guard let credit = event.tackle, let helper = credit.assistID else { continue }
                expected[helper, default: (0, 0, 0)].assists += 1
                if credit.equal { expected[credit.playerID, default: (0, 0, 0)].assists += 1 }
            }
            for (id, line) in expected {
                let recorded = try XCTUnwrap(record.players[id]?.recordedTackles)
                XCTAssertGreaterThanOrEqual(recorded.assists, line.assists)
            }
        }
    }
}
