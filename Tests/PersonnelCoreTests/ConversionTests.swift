import XCTest
@testable import PersonnelCore

final class ConversionTests: XCTestCase {
    private let clubs = Career(seed: 64511).clubs

    private func touchdown(kicked: Bool) throws -> PlayEvent {
        let scoring = try AvailableRoster(clubs[0]), defending = try AvailableRoster(clubs[1])
        let runner = scoring.specialist(.rb)
        // A two-point score by the defense needs both a true targeted interception and a return past the offense.
        let trials = kicked ? 1_800 : 12_000
        for seed in 1...trials {
            var draw = RandomSource(seed: UInt64(seed))
            var event = PlayEvent(id: 3, quarter: 4, seconds: 7, offenseID: 0, down: 2, toGo: 1,
                                  spot: 99, kind: .run, yards: 1)
            event.offensiveUnit = [runner.id]
            event.carrierID = runner.id
            event.points = 6
            event.scoringTeam = 0
            event.scoringSeconds = 0
            if kicked {
                Conversion.kick(&event, scoring: scoring, defending: defending, result: 0.99, draw: &draw)
                // The kick blocker and the player who scored can be different people.
                if let returned = event.defensiveTryReturn, returned.returnerID != event.tryBlockerID { return event }
            } else {
                let matchup = Conversion.GoalLineMatchup(scoring: scoring, defending: defending, quarter: 4,
                                                          seconds: 17, margin: 1, wear: [:], draw: &draw)
                Conversion.twoPoints(&event, matchup: matchup, defending: defending, result: 0.99, draw: &draw)
                if event.defensiveTryReturn != nil { return event }
            }
        }
        return try XCTUnwrap(nil as PlayEvent?, "Fixture failed to produce the required return.")
    }

    func testInteriorAndWideKickRushersCanBlockTheKick() throws {
        let scoring = try AvailableRoster(clubs[0]), defending = try AvailableRoster(clubs[1])
        let positions = Dictionary(uniqueKeysWithValues: defending.healthy.map { ($0.id, $0.position) })
        var groups = Set<Position>()
        for seed in 0..<512 {
            var draw = RandomSource(seed: UInt64(seed))
            var tryPlay = PlayEvent(id: 0, quarter: 2, seconds: 87, offenseID: 0, down: 1, toGo: 2, spot: 98,
                                    kind: .run, yards: 2)
            tryPlay.scoringTeam = 0
            tryPlay.points = 6
            Conversion.kick(&tryPlay, scoring: scoring, defending: defending, result: 0.99, draw: &draw)
            if let id = tryPlay.tryBlockerID {
                XCTAssertTrue(tryPlay.extraPointPersonnel!.rushing.contains(id))
                groups.insert(try XCTUnwrap(positions[id]))
            }
        }
        XCTAssertEqual(groups, [.dt, .edge, .lb, .cb, .s])
    }

    func testTwoClubsScoreOnSameSnapAndTheDefensiveReturnSuppliesTheWinner() throws {
        for kicked in [true, false] {
            var event = try touchdown(kicked: kicked)
            // A tying TD at expiration permits a kick. After a one-point go-ahead TD the staff tries two with time left.
            if !kicked { event.seconds = 24; event.scoringSeconds = 17 }
            let conversion = try XCTUnwrap(event.defensiveTryReturn)
            XCTAssertEqual(conversion.clubID, 1)
            XCTAssertEqual(conversion.source, kicked ? .blockedKick : .interceptedPass)
            if kicked {
                let unit = try XCTUnwrap(event.extraPointPersonnel)
                XCTAssertTrue(unit.rushing.contains(conversion.returnerID))
                XCTAssertTrue(unit.rushing.contains(try XCTUnwrap(event.tryBlockerID)))
                XCTAssertNil(event.scrimmageTry)
            } else {
                let unit = try XCTUnwrap(event.scrimmageTry)
                XCTAssertEqual(unit.interceptedBy, conversion.returnerID)
                XCTAssertTrue(unit.defense.contains(conversion.returnerID))
                XCTAssertTrue(unit.offense.contains(try XCTUnwrap(unit.passerID)))
                XCTAssertTrue(unit.offense.contains(try XCTUnwrap(unit.finisherID)))
                XCTAssertNil(event.extraPointKickerID)
            }
            let priorScores = kicked ? [3, 3] : [2, 3]
            var record = GameRecord(homeID: 0, awayID: 1)
            for (i, points) in priorScores.enumerated() {
                var earlier = PlayEvent(id: i, quarter: 2, seconds: 44, offenseID: 1, down: 4, toGo: 3, spot: 80,
                                        kind: points == 2 ? .sack : .fieldGoal, yards: 0)
                earlier.points = points
                earlier.scoringTeam = 1
                record.append(earlier)
            }
            record.append(event)
            let encoded = try PropertyListEncoder().encode(record)
            let restored = try PropertyListDecoder().decode(GameRecord.self, from: encoded)
            XCTAssertEqual(restored.homePoints, 6)
            XCTAssertEqual(restored.awayPoints, kicked ? 8 : 7)
            let summary = try XCTUnwrap(restored.scoringSummary)
            let row = try XCTUnwrap(summary.decisivePlay(home: 0))
            XCTAssertEqual(row.scoreChange(home: 0), kicked ? "6–0 → 6–6 → 8–6" : "5–0 → 5–6 → 7–6")
            XCTAssertEqual(row.change(home: 0), kicked ? "TD ties game · Defense takes lead" : "TD takes lead · Defense retakes lead")
            XCTAssertEqual(summary.decidingScore(for: row, home: 0), .defensiveTry)
            XCTAssertEqual(row.clock, kicked ? "Q4 0:00" : "Q4 0:17")
            XCTAssertNil(row.drive)
            XCTAssertEqual(event.filmClock, kicked ? "Q4 0:07" : "Q4 0:24")
            XCTAssertTrue(event.film(name: String.init).result.contains("defensive two-point return"))
            XCTAssertTrue(row.conversionDetail(name: String.init, clubName: { self.clubs[$0].name })!.contains(clubs[1].name))
            XCTAssertTrue(row.decidingScorer(.defensiveTry, name: String.init)!.contains(String(conversion.returnerID)))
            XCTAssertEqual(BoxStat.points.contribution(event, for: 0), 6)
            XCTAssertEqual(BoxStat.points.contribution(event, for: 1), 2)
            let player = try XCTUnwrap(restored.players[conversion.returnerID])
            XCTAssertEqual(player.defensiveTryReturns, 1)
            XCTAssertEqual(player.snaps, 1)
            let trySnap = try XCTUnwrap(restored.snaps(for: conversion.returnerID).first)
            XCTAssertEqual(trySnap.clock, row.clock)
            XCTAssertEqual(trySnap.conversion?.tryingClub, 0)
            XCTAssertEqual(trySnap.conversion?.participantClub, 1)
            XCTAssertTrue(trySnap.conversion!.role.contains("2"))
            for (id, line) in restored.players { XCTAssertEqual(restored.snaps(for: id).count, line.snaps) }

            XCTAssertEqual(player.specialSnaps ?? 0, kicked ? 1 : 0)
            XCTAssertEqual(player.interceptionsMade ?? 0, 0)
            XCTAssertEqual(player.returnTD ?? 0, 0)
            XCTAssertEqual(player.takeaways, 0)
            XCTAssertEqual(restored.players.values.reduce(0) { $0 + $1.rushTD }, 1)
            let isDefense = restored.participants(for: 1)
            XCTAssertTrue(isDefense.contains(conversion.returnerID))
            XCTAssertFalse(restored.participants(for: 0).contains(conversion.returnerID))
            var season = PlayerLine()
            season.add(player)
            season.add(player)
            var career = PlayerLine()
            career.add(season)
            XCTAssertEqual(career.defensiveTryReturns, 2)
        }
    }

    func testTryCanTieWithoutAWinningDriveOrChangeTheOriginalTouchdownClub() throws {
        var prior = PlayEvent(id: 0, quarter: 3, seconds: 58, offenseID: 1, down: 1, toGo: 1, spot: 99, kind: .run, yards: 1)
        prior.points = 6; prior.scoringTeam = 1
        var two = PlayEvent(id: 1, quarter: 4, seconds: 20, offenseID: 1, down: 3, toGo: 4, spot: 2, kind: .sack, yards: -2)
        two.points = 2; two.scoringTeam = 0
        var attempt = try touchdown(kicked: true)
        attempt.seconds = 18
        attempt.scoringSeconds = 11
        var game = GameRecord(homeID: 0, awayID: 1)
        for snap in [prior, two, attempt] { game.append(snap) }
        let summary = try XCTUnwrap(game.scoringSummary)
        XCTAssertEqual(summary.plays.last?.change(home: 0), "Defensive return ties the game")
        XCTAssertEqual(summary.plays.last?.scoreChange(home: 0), "6–2 → 6–8 → 8–8")
        XCTAssertNil(summary.decisivePlay(home: 0))
    }
}
