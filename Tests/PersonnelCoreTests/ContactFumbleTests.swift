import Foundation
import XCTest
@testable import PersonnelCore

final class ContactFumbleTests: XCTestCase {
    private func play(_ kind: PlayKind, yards: Int, down: Int = 2) -> PlayEvent {
        var play = PlayEvent(id: 0, quarter: 2, seconds: 400, offenseID: 8, down: down, toGo: 7, spot: 41, kind: kind, yards: yards)
        play.passerID = 10
        play.targetID = kind == .completion ? 85 : nil
        play.carrierID = kind == .scramble ? 10 : nil
        play.offensiveUnit = [10, 85]
        play.defensiveUnit = [91, 52]
        return play
    }

    func testAForcedFumbleKeepsThePlayAndCreditsEachPlayerOnce() throws {
        for kind in [PlayKind.completion, .sack, .scramble] {
            for lost in [false, true] {
                var event = play(kind, yards: kind == .sack ? -5 : 9)
                event.tackle = TackleCredit(playerID: 91)
                if kind == .sack { event.defenderID = 91 }
                let carrier = kind == .completion ? 85 : 10
                let recoverer = lost ? 52 : carrier
                event.contactFumble = ContactFumble(carrierID: carrier, forcedBy: 91, recoveredBy: recoverer, lost: lost)
                event.finishTackleChart()
                XCTAssertEqual(event.tackle, TackleCredit(playerID: 91))
                var game = GameRecord(homeID: 8, awayID: 3)
                game.append(event)
                let saved = try JSONDecoder().decode(GameRecord.self, from: JSONEncoder().encode(game))
                XCTAssertEqual(saved, game)
                let passer = try XCTUnwrap(saved.players[10]), forcer = try XCTUnwrap(saved.players[91])
                XCTAssertEqual([passer.completions, passer.sacksTaken, passer.rushes],
                               [kind == .completion ? 1 : 0, kind == .sack ? 1 : 0, kind == .scramble ? 1 : 0])
                if kind == .completion { XCTAssertEqual([passer.passYards, saved.players[85]?.receivingYards], [9, 9]) }
                if kind == .scramble { XCTAssertEqual(passer.rushYards, 9) }
                XCTAssertEqual(forcer.defensiveSacks, kind == .sack ? 1 : 0)
                XCTAssertEqual(forcer.recordedTackles?.solo, 1)
                XCTAssertEqual(forcer.contactFumbles, ContactFumbleLine(forced: 1))
                XCTAssertEqual(forcer.takeaways, 0)
                XCTAssertEqual(saved.players[carrier]?.contactFumbles,
                               ContactFumbleLine(fumbles: 1, lost: lost ? 1 : 0, ownRecoveries: lost ? 0 : 1))
                XCTAssertEqual(saved.players[52]?.takeaways ?? 0, lost ? 1 : 0)
                if lost {
                    XCTAssertEqual(saved.players[52]?.contactFumbles, ContactFumbleLine(opponentRecoveries: 1))
                    // Falling on the ball is not a tackle.
                    XCTAssertNil(saved.players[52]?.recordedTackles)
                }
                XCTAssertEqual(BoxStat.turnovers.contribution(event, for: 8), lost ? 1 : nil)
                XCTAssertNil(BoxStat.turnovers.contribution(event, for: 3))
                var season = PlayerLine()
                season.add(try XCTUnwrap(saved.players[carrier]))
                season.add(try XCTUnwrap(saved.players[carrier]))
                XCTAssertEqual(season.contactFumbles?.fumbles, 2)
                XCTAssertEqual(season.contactFumbles?.lost, lost ? 2 : 0)
                let film = event.film(name: { String($0) })
                XCTAssertTrue(film.result.hasSuffix(lost ? "fumble lost" : "fumble retained"))
                XCTAssertTrue(film.credits.contains { $0.line == "Forced fumble: 91" })
                XCTAssertTrue(film.credits.contains { $0.line == "Recovered by: \(recoverer)" })
            }
        }
    }

    func testAHelperWhoForcesTheFumbleKeepsHisAssistAndAnUnforcedOneAddsNoForce() throws {
        for shared in [true, false] {
            var event = play(.sack, yards: -5)
            var pass = PassEvidence(lookedDeep: false, target: nil, routeTime: 2, pressureTime: 2, actionTime: 2.3,
                                    separated: false, pressured: true, result: .sacked, yards: -5)
            pass.sackFinish = SackFinish(firstID: 91, sharedID: shared ? 52 : nil, tackleAssistID: 52, firstContact: 2.3,
                                         sharedContact: shared ? 2.4 : nil, securedAt: 2.6)
            event.pass = pass
            event.defenderID = 91
            event.contactFumble = ContactFumble(carrierID: 10, forcedBy: 52, recoveredBy: 10, lost: false)
            event.finishTackleChart()
            XCTAssertEqual(event.tackle, TackleCredit(playerID: 91, assistID: 52))
            var game = GameRecord(homeID: 8, awayID: 3)
            game.append(event)
            XCTAssertEqual(game.players[52]?.recordedTackles, TackleLine(assists: 1))
            XCTAssertEqual(game.players[52]?.contactFumbles?.forced, 1)
            XCTAssertEqual(game.players[52]?.defensiveSacks, shared ? 0.5 : 0)
            XCTAssertEqual(game.players[91]?.defensiveSacks, shared ? 0.5 : 1)
            XCTAssertNil(game.players[91]?.contactFumbles)
        }
        var handled = play(.completion, yards: 4)
        handled.contactFumble = ContactFumble(carrierID: 85, forcedBy: nil, recoveredBy: 85, lost: false)
        handled.finishTackleChart()
        XCTAssertNil(handled.tackle)
        XCTAssertFalse(handled.film(name: { String($0) }).credits.contains { $0.label == "Forced fumble" })
    }

    func testOnlyALiveCarrierMetByARecordedTacklerCanFumble() throws {
        let league = Career(seed: 64513)
        let group = Formation(attackers: try AvailableRoster(league.clubs[0]), defenders: try AvailableRoster(league.clubs[1]),
                              nickel: false, heavy: false, targetDraw: 0, leftEdge: true, offensiveWear: [:], defensiveWear: [:])
        var sack = play(.sack, yards: -6)
        sack.passerID = group.passer.id
        sack.defenderID = group.defense[0].id
        func fumbles(_ event: PlayEvent) -> [ContactFumble] {
            (0..<2_000).compactMap { ContactFumble.resolve(event, group: group, seed: $0 &* 0x9e3779b97f4a7c15) }
        }
        let strips = fumbles(sack)
        XCTAssertEqual(strips, fumbles(sack), "The same saved random state gives the same fumble.")
        XCTAssertTrue(strips.contains { $0.lost } && strips.contains { !$0.lost })
        for strip in strips {
            XCTAssertEqual(strip.forcedBy, group.defense[0].id)
            XCTAssertEqual(strip.lost, group.defense.contains { $0.id == strip.recoveredBy })
        }
        var catchAndRun = play(.completion, yards: 8)
        catchAndRun.targetID = group.target.id
        XCTAssertTrue(fumbles(catchAndRun).isEmpty, "No recorded tackler means no contact.")
        catchAndRun.tackle = TackleCredit(playerID: group.defense[6].id)
        XCTAssertFalse(fumbles(catchAndRun).isEmpty)
        for yards in [59, -41] {
            var ended = catchAndRun
            ended.yards = yards
            XCTAssertTrue(fumbles(ended).isEmpty, "Crossing a goal line ends the play before contact.")
        }
        var dropped = catchAndRun
        dropped.kind = .incompletion
        XCTAssertTrue(fumbles(dropped).isEmpty)
        var slide = play(.scramble, yards: 6)
        slide.carrierID = group.passer.id
        slide.tackle = TackleCredit(playerID: group.defense[6].id)
        var pass = PassEvidence(lookedDeep: false, target: nil, routeTime: 2, pressureTime: 2, actionTime: 2.3,
                                separated: false, pressured: true, result: .scrambled, yards: 6)
        slide.pass = pass
        XCTAssertFalse(fumbles(slide).isEmpty)
        pass.scrambleSlide = true
        slide.pass = pass
        XCTAssertTrue(fumbles(slide).isEmpty)
    }

    func testALostStripIsTheTrailingTeamsFinalChanceAndOlderPlaysStayUncharted() throws {
        var game = GameRecord(homeID: 8, awayID: 3)
        game.awayPoints = 3
        var event = play(.sack, yards: -5, down: 1)
        event.quarter = 4
        event.seconds = 70
        event.contactFumble = ContactFumble(carrierID: 10, forcedBy: 91, recoveredBy: 52, lost: true)
        var kneel = PlayEvent(id: 1, quarter: 4, seconds: 60, offenseID: 3, down: 1, toGo: 10, spot: 64, kind: .kneel, yards: -1)
        kneel.carrierID = 4
        game.append(event)
        game.append(kneel)
        XCTAssertEqual(game.finalChance?.id, event.id)
        game.events[0].contactFumble = nil
        XCTAssertNil(game.finalChance)

        let older = game.events[0]
        let saved = try JSONEncoder().encode(older)
        XCTAssertFalse(String(decoding: saved, as: UTF8.self).contains("contactFumble"))
        XCTAssertNil(try JSONDecoder().decode(PlayEvent.self, from: saved).contactFumble)
        let line = try JSONEncoder().encode(PlayerLine())
        XCTAssertNil(try JSONDecoder().decode(PlayerLine.self, from: line).contactFumbles)
    }

    func testLiveFumblesKeepPossessionSpotDownAndCreditsThroughTheBoxScore() throws {
        let league = Career(seed: 64513)
        var seen = Set<String>()
        let wanted: Set<String> = ["completion lost", "completion kept", "sack lost", "sack kept",
                                   "scramble lost", "scramble kept", "first scramble contact", "assisting forcer",
                                   "sack kept by a teammate", "completion kept by a teammate", "travel",
                                   "run lost", "run kept", "run kept by a teammate", "run unforced",
                                   "completion advanced by the offense",
                                   "run recovered by the pursuit", "run recovery run with"]
        // A retained scramble fumble is rare. Stop when every required outcome has appeared.
        for seed in UInt64(1)...1800 where !wanted.isSubset(of: seen) {
            var match = try FootballGame(home: league.clubs[Int(seed) % 32], away: league.clubs[Int(seed + 1) % 32], seed: seed)
            let game = match.finish()
            for (index, play) in game.events.enumerated() {
                // A fumble on an interception or punt return has its own test.
                guard let loose = play.contactFumble, play.kind != .interception, play.kind != .punt else { continue }
                let carrier = play.kind == .completion ? play.targetID : play.kind == .sack ? play.passerID : play.carrierID
                XCTAssertEqual(loose.carrierID, carrier)
                if loose.forcedBy == nil {
                    // Only a designed runner with no recorded tackler, or a quarterback who loses the snap, can lose the ball on his own.
                    XCTAssertTrue(play.kind == .run || play.kind == .abortedSnap)
                    XCTAssertNil(play.tackle)
                    if play.kind == .run { seen.insert("run unforced") }
                }
                let forcer = loose.forcedBy ?? -1
                if loose.forcedBy != nil { XCTAssertTrue(play.defensiveUnit.contains(forcer)) }
                if let recoverer = loose.recoveredBy {
                    XCTAssertTrue((loose.lost ? play.defensiveUnit : play.offensiveUnit).contains(recoverer))
                } else { XCTAssertEqual(loose.outOfBounds, true) }
                if loose.forcedBy != nil { XCTAssertTrue(play.tackle?.playerID == forcer || play.tackle?.assistID == forcer) }
                XCTAssertNotEqual(play.ranOutOfBounds, true)
                let travel = try XCTUnwrap(loose.travel)
                if travel != 0 { seen.insert("travel") }
                if (loose.advance ?? 0) > 0 && loose.lost { seen.insert("return") }
                if loose.outOfBounds == true { seen.insert("out of bounds") }
                XCTAssertEqual(play.turnoverLostBy, loose.lost ? play.offenseID : nil)
                if loose.lost { XCTAssertFalse(play.firstDown) }
                seen.insert("\(play.kind.rawValue) \(loose.lost ? "lost" : "kept")")
                if play.kind == .scramble, play.pass?.scrambleTacklerID == nil { seen.insert("first scramble contact") }
                if play.tackle?.assistID == forcer { seen.insert("assisting forcer") }
                if !loose.lost, loose.recoveredBy != loose.carrierID { seen.insert("\(play.kind.rawValue) kept by a teammate") }
                // The second level and the secondary chase a designed run from the snap, so one of them who made no
                // contact can still get to the ball.
                if play.kind == .run, loose.lost, let recoverer = loose.recoveredBy,
                   play.defensiveUnit[4...].contains(recoverer), play.firstRunContact?.defenderID != recoverer,
                   play.tackle?.playerID != recoverer, play.tackle?.assistID != recoverer, loose.forcedBy != recoverer {
                    seen.insert("run recovered by the pursuit")
                }

                // The offense runs with its own recovery only on a catch or a designed run, which place the defenders
                // downfield, and only the fumbler can on fourth down or after the two-minute warning.
                if !loose.lost, loose.advance != nil { XCTAssertTrue(play.kind == .completion || play.kind == .run) }
                let late = play.down == 4 || FootballGame.afterTwoMinuteWarning(quarter: play.quarter, playoff: false, seconds: play.seconds)
                if !loose.lost, let advance = loose.advance {
                    XCTAssertFalse(late && loose.recoveredBy != loose.carrierID)
                    if advance > 0 { seen.insert("\(play.kind.rawValue) advanced by the offense") }
                }
                // The run places the pursuit, so a recoverer in the field of play runs with it when the rules let him.
                // A handoff lost at the mesh never became a carry: no one met the runner and the ball did not travel.
                let meshExchange = loose.forcedBy == nil && play.firstRunContact == nil && travel == 0
                if play.kind == .run, !meshExchange, !loose.lost, loose.recoveredBy != nil, (1..<100).contains(play.spot + play.yards + travel),
                   !(late && loose.recoveredBy != loose.carrierID) {
                    XCTAssertNotNil(loose.advance)
                    seen.insert("run recovery run with")
                }

                let before = game.through(index), after = game.through(index + 1)
                func change(_ id: Int, _ value: (PlayerLine) -> Int) -> Int {
                    value(after.players[id] ?? PlayerLine()) - value(before.players[id] ?? PlayerLine())
                }
                if loose.forcedBy != nil {
                    XCTAssertEqual(change(forcer) { $0.contactFumbles?.forced ?? 0 }, 1)
                    XCTAssertEqual(change(forcer) {
                        ($0.recordedTackles?.solo ?? 0) + ($0.recordedTackles?.withAssist ?? 0) + ($0.recordedTackles?.assists ?? 0)
                    }, 1)
                }
                XCTAssertEqual(change(loose.carrierID) { $0.contactFumbles?.lost ?? 0 }, loose.lost ? 1 : 0)
                // A touchdown after the ball came loose is the recoverer's, not a rushing or receiving touchdown.
                XCTAssertEqual(change(loose.carrierID) {
                    $0.rushTD + $0.receivingTD + ($0.rushUsage?.runs.values.reduce(0) { $0 + $1.touchdowns } ?? 0)
                }, 0)
                if let recoverer = loose.recoveredBy {
                    XCTAssertEqual(change(recoverer) { $0.takeaways }, loose.lost ? 1 : 0)
                    // Recovering the ball is not a tackle. He has one only if he is the recorded tackler or helper.
                    let made = play.tackle?.playerID == recoverer || play.tackle?.assistID == recoverer
                    XCTAssertEqual(change(recoverer) {
                        ($0.recordedTackles?.solo ?? 0) + ($0.recordedTackles?.withAssist ?? 0) + ($0.recordedTackles?.assists ?? 0)
                    }, made ? 1 : 0)
                    XCTAssertEqual(change(recoverer) { $0.contactFumbles?.recoveryYards ?? 0 }, max(0, loose.advance ?? 0))
                    XCTAssertEqual(change(recoverer) { $0.contactFumbles?.recoveryTouchdowns ?? 0 }, play.points >= 6 ? 1 : 0)
                }

                // Where the loose ball finished decides the score and the next snap.
                let fumbled = play.spot + play.yards, ended = fumbled + travel, advance = loose.advance ?? 0
                let restricted = loose.recoveredBy != loose.carrierID
                    && (play.down == 4 || FootballGame.afterTwoMinuteWarning(quarter: play.quarter, playoff: false, seconds: play.seconds))
                enum Next: Equatable { case offense(Int), defense(Int), offenseScores, defenseScores, safety }
                let expected: Next
                if loose.outOfBounds == true {
                    expected = ended >= 100 ? .defense(80) : ended <= 0 ? .safety : .offense(min(ended, fumbled))
                } else if loose.lost {
                    expected = ended >= 100 ? .defense(80) : ended - advance <= 0 ? .defenseScores : .defense(ended - advance)
                } else {
                    let at = restricted ? min(ended, fumbled) : ended + advance
                    expected = at >= 100 ? .offenseScores : at <= 0 ? .safety : .offense(at)
                }
                switch expected {
                // A touchdown's points include its try.
                case .offenseScores: XCTAssertGreaterThanOrEqual(play.points, 6); XCTAssertEqual(play.scoringTeam, play.offenseID)
                case .defenseScores: XCTAssertGreaterThanOrEqual(play.points, 6); XCTAssertNotEqual(play.scoringTeam, play.offenseID)
                case .safety: XCTAssertEqual(play.points, 2); XCTAssertNotEqual(play.scoringTeam, play.offenseID)
                default: XCTAssertEqual(play.points, 0)
                }
                guard index + 1 < game.events.count else { continue }
                let next = game.events[index + 1]
                guard next.quarter == play.quarter, next.kind != .kickoff else { continue }
                switch expected {
                case let .defense(line):
                    // `line` is measured from the offense's goal.
                    XCTAssertNotEqual(next.offenseID, play.offenseID)
                    XCTAssertEqual(next.spot, 100 - line)
                    XCTAssertEqual(next.down, 1)
                case let .offense(line):
                    let turnedOver = play.down == 4 && !play.firstDown
                    XCTAssertEqual(next.offenseID != play.offenseID, turnedOver)
                    XCTAssertEqual(next.spot, turnedOver ? 100 - line : line)
                    XCTAssertEqual(play.firstDown, line >= play.spot + play.toGo)
                    XCTAssertEqual(next.down, turnedOver || play.firstDown ? 1 : play.down + 1)
                default: XCTFail("A score is followed by a kickoff")
                }
            }
        }
        XCTAssertEqual(wanted.subtracting(seen), [])
    }
}
