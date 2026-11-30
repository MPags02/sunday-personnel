import XCTest
@testable import PersonnelCore

final class ContactFumbleTests: XCTestCase {
    func testStripperCanAssistWhileAnUnforcedCarryHasNoDefensiveStop() throws {
        var play = PlayEvent(id: 1, quarter: 1, seconds: 240, offenseID: 8, down: 1, toGo: 10,
                             spot: 37, kind: .run, yards: 4)
        play.carrierID = 22
        play.offensiveUnit = [22, 70]
        play.defensiveUnit = [91, 52]
        play.tackle = TackleCredit(playerID: 91, assistID: 52)
        play.contactFumble = ContactFumble(carrierID: 22, forcedBy: 52, recoveredBy: 70, lost: false)
        play.finishTackleChart()
        XCTAssertEqual(play.tackle, TackleCredit(playerID: 91, assistID: 52))
        XCTAssertNil(play.turnoverLostBy)
        var handled = play
        handled.contactFumble = ContactFumble(carrierID: 22, forcedBy: nil, recoveredBy: 91, lost: true)
        handled.finishTackleChart()
        XCTAssertNil(handled.tackle)
        XCTAssertEqual(handled.turnoverLostBy, 8)
        var game = GameRecord(homeID: 8, awayID: 3)
        game.append(play)
        game.append(handled)
        let saved = try JSONDecoder().decode(GameRecord.self, from: JSONEncoder().encode(game))
        XCTAssertEqual(saved.players[22]?.rushes, 2)
        XCTAssertEqual(saved.players[22]?.rushYards, 8)
        XCTAssertEqual(saved.players[22]?.contactFumbles?.lost, 1)
        XCTAssertEqual(saved.players[52]?.contactFumbles?.forced, 1)
        XCTAssertEqual(saved.players[70]?.contactFumbles?.ownRecoveries, 1)
        XCTAssertEqual(saved.players[91]?.contactFumbles?.opponentRecoveries, 1)
        XCTAssertFalse(handled.film(name: String.init).credits.contains { $0.label == "Forced fumble" })
    }

    func testStripKeepsTheUnderlyingPlayAndCreditsThePlayersWhoHandledTheBall() throws {
        for kind in [PlayKind.completion, .sack, .scramble] {
            for lost in [false, true] {
                var play = PlayEvent(id: 1, quarter: 2, seconds: 88, offenseID: 8, down: 3, toGo: 7,
                                     spot: 41, kind: kind, yards: kind == .sack ? -5 : 9)
                play.passerID = 10
                play.targetID = kind == .completion ? 85 : nil
                play.carrierID = kind == .scramble ? 10 : nil
                play.defenderID = 91
                let fumbler = play.targetID ?? 10
                let recoverer = lost ? 52 : fumbler
                play.contactFumble = ContactFumble(carrierID: fumbler, forcedBy: 91, recoveredBy: recoverer, lost: lost)
                var game = GameRecord(homeID: 8, awayID: 3)
                game.append(play)
                let saved = try JSONDecoder().decode(GameRecord.self, from: JSONEncoder().encode(game))
                XCTAssertEqual(saved.events.first?.contactFumble, play.contactFumble)
                XCTAssertEqual(saved.players[10]?.attempts, kind == .completion ? 1 : 0)
                XCTAssertEqual(saved.players[10]?.sacksTaken, kind == .sack ? 1 : 0)
                XCTAssertEqual(saved.players[10]?.rushes, kind == .scramble ? 1 : 0)
                if kind == .completion {
                    XCTAssertEqual(saved.players[85]?.receivingYards, 9)
                    XCTAssertEqual(saved.players[10]?.passYards, 9)
                }
                XCTAssertEqual(saved.players[fumbler]?.contactFumbles?.fumbles, 1)
                XCTAssertEqual(saved.players[fumbler]?.contactFumbles?.lost, lost ? 1 : 0)
                XCTAssertEqual(saved.players[91]?.contactFumbles?.forced, 1)
                XCTAssertEqual(saved.players[91]?.takeaways, 0)
                XCTAssertEqual(saved.players[recoverer]?.contactFumbles?.ownRecoveries, lost ? 0 : 1)
                XCTAssertEqual(saved.players[recoverer]?.takeaways, lost ? 1 : 0)
                XCTAssertEqual(BoxStat.turnovers.contribution(play, for: 8), lost ? 1 : nil)
                var season = PlayerLine()
                season.add(try XCTUnwrap(saved.players[fumbler]))
                season.add(try XCTUnwrap(saved.players[fumbler]))
                XCTAssertEqual(season.contactFumbles?.fumbles, 2)
                let film = play.film(name: String.init)
                XCTAssertTrue(film.credits.contains { $0.line == "Forced fumble: 91" })
                XCTAssertTrue(film.credits.contains { $0.line == "Recovered by: \(recoverer)" })
            }
        }
    }

    func testRestrictedTeammateRecoveryUsesTheWorseSpotAndOtherRecoveriesKeepTheirMark() {
        for recovery in [24, 32] {
            for teammate in [true, false] {
                for restricted in [true, false] {
                    let chart = PocketFumble(fumbleSpot: 27, recoverySpot: recovery, recoveredByTeammate: teammate, restricted: restricted)
                    XCTAssertEqual(chart.deadSpot, teammate && restricted ? min(recovery, 27) : recovery)
                }
            }
        }
        XCTAssertTrue(FootballGame.hasTwoMinuteWarning(quarter: 5, playoff: false))
        XCTAssertFalse(FootballGame.hasTwoMinuteWarning(quarter: 5, playoff: true))
        XCTAssertTrue(FootballGame.hasTwoMinuteWarning(quarter: 6, playoff: true))
    }

    func testLiveStripsPreservePossessionSpotAndTheOriginalStatThroughGames() throws {
        let clubs = Career(seed: 64513).clubs
        var kinds = Set<String>(), own = false, lost = false, firstScrambleContact = false
        for seed in UInt64(1)...320 {
            var game = try FootballGame(home: clubs[0], away: clubs[1], seed: seed)
            let book = game.finish()
            for (offset, play) in book.events.enumerated() {
                guard let loose = play.contactFumble else { continue }
                if let forcer = loose.forcedBy {
                    XCTAssertTrue(play.defensiveUnit.contains(forcer))
                    XCTAssertTrue(play.tackle?.playerID == forcer || play.tackle?.assistID == forcer)
                } else {
                    XCTAssertEqual(play.kind, .run)
                    XCTAssertNil(play.tackle)
                }
                XCTAssertTrue((loose.lost ? play.defensiveUnit : play.offensiveUnit).contains(loose.recoveredBy))
                XCTAssertTrue(play.offensiveUnit.contains(loose.carrierID))
                let ballCarrier = play.kind == .run ? play.carrierID : play.kind == .completion ? play.targetID : play.passerID
                XCTAssertEqual(ballCarrier, loose.carrierID)
                if let pocket = loose.pocket {
                    XCTAssertEqual(play.kind, .sack)
                    XCTAssertEqual(play.yards, min(0, pocket.deadSpot - play.spot))
                    XCTAssertTrue((1..<100).contains(pocket.fumbleSpot) && (1..<100).contains(pocket.recoverySpot))
                }
                XCTAssertEqual(play.points, 0)
                XCTAssertNotEqual(play.ranOutOfBounds, true)
                XCTAssertEqual(play.turnoverLostBy, loose.lost ? play.offenseID : nil)
                if play.kind == .scramble && play.pass?.scrambleTacklerID == nil { firstScrambleContact = true }
                kinds.insert(play.kind.rawValue)
                own = own || !loose.lost
                lost = lost || loose.lost
                if offset + 1 < book.events.count {
                    let next = book.events[offset + 1]
                    if next.quarter == play.quarter && next.kind != .kickoff {
                        let changed = loose.lost || (play.down == 4 && !play.firstDown)
                        XCTAssertEqual(next.offenseID == play.offenseID, !changed)
                        let end = loose.pocket?.deadSpot ?? (play.spot + play.yards)
                        XCTAssertEqual(next.spot, changed ? 100 - end : end)
                    }
                }
            }
            if kinds.count == 4 && own && lost && firstScrambleContact { break }
        }
        XCTAssertEqual(kinds, ["completion", "sack", "scramble", "run"])
        XCTAssertTrue(own && lost)
        XCTAssertTrue(firstScrambleContact)
    }
}
