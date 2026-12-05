import Foundation
import XCTest
@testable import PersonnelCore

final class CompletedTackleTests: XCTestCase {
    /// Checks every recorded tackle against its play and the box score, and notes each kind of finish.
    private func reconcile(_ book: GameRecord, seen: inout Set<String>) throws -> [Int: TackleLine] {
        var observed = [Int: TackleLine]()
        for play in book.events {
            let pushOut = play.completionBoundary?.forcedBy
            let unforcedExit = play.ranOutOfBounds == true && play.runRead?.openStop?.forcedOut != true && pushOut == nil
            if let pushOut {
                XCTAssertEqual(play.tackle, TackleCredit(playerID: pushOut))
            }
            // A loose ball can be carried into an end zone after the tackle that knocked it out (#35).
            let excluded = (play.points > 0 && play.contactFumble == nil) || unforcedExit || play.readOption?.slid == true ||
                [.fumble, .kneel, .incompletion, .offensivePenalty, .defensivePenalty].contains(play.kind)
            // An onside kick or touchback has no return to stop (#403).
            if excluded || (play.kind == .kickoff && play.returnerID == nil) {
                XCTAssertNil(play.tackle)
                if play.ranOutOfBounds == true {
                    XCTAssertNil(play.pass?.scrambleTacklerID)
                    XCTAssertNil(play.pass?.catchPursuit?.supportTacklerID)
                    seen.insert("sideline")
                }
                continue
            }
            if play.kind == .interception {
                XCTAssertEqual(play.tackle?.playerID, play.interceptionRun?.pursuerID)
            }
            if play.kind == .kickoff { XCTAssertNotNil(play.tackle, "Every kickoff return short of a score is stopped by a coverage man.") }
            guard let credit = play.tackle else {
                if play.firstRunContact?.escaped == true { seen.insert("escaped first contact") }
                continue
            }
            let special = play.kind == .punt
            let unit = special || play.kind == .interception ? play.offensiveUnit : play.defensiveUnit
            XCTAssertTrue(unit.contains(credit.playerID))
            if credit.assistID == nil { XCTAssertNil(credit.shared, "Only two defenders can share a tackle.") }
            func record(_ id: Int, assisted: Bool) {
                var line = observed[id] ?? TackleLine()
                if play.kind == .kickoff {
                    if assisted { line.kickoffAssists = (line.kickoffAssists ?? 0) + 1 }
                    else { line.kickoffTackles = (line.kickoffTackles ?? 0) + 1 }
                } else if special && play.puntStopID != nil { line.puntReturnStops += 1 }
                else if special { line.puntTacklesAtTenOrMore = (line.puntTacklesAtTenOrMore ?? 0) + 1 }
                else if assisted { line.assists += 1 }
                else if credit.assistID != nil { line.withAssist += 1 }
                else { line.solo += 1 }
                observed[id] = line
            }
            if let assist = credit.assistID {
                XCTAssertNotEqual(assist, credit.playerID)
                XCTAssertTrue(unit.contains(assist))
                if play.kind == .run {
                    // A held runner's helper, or a defender who reached the stop at the whistle (#355).
                    XCTAssertNotEqual(play.ranOutOfBounds, true, "A runner forced out has no pile.")
                    XCTAssertNotNil(credit.shared)
                } else if play.kind == .completion {
                    // The receiver was held by his first tackler. Nobody beat him or ran him down.
                    XCTAssertEqual(play.pass?.result, .caught)
                    XCTAssertNil(play.pass?.catchPursuit)
                    XCTAssertNil(play.pass?.screenRecovery, "A front defender who beat the original tackler stops the back alone.")
                    XCTAssertNotNil(credit.shared)
                    seen.insert(play.pass?.screen == nil ? "reception with help" : "screen with help")
                } else if play.kind == .kickoff {
                    XCTAssertNil(credit.shared)
                    seen.insert("kickoff with help")
                } else {
                    XCTAssertNil(credit.shared)
                    XCTAssertEqual(play.kind, .sack)
                    XCTAssertEqual(assist, play.pass?.sackFinish?.tackleAssistID)
                    seen.insert(play.pass?.sackFinish?.sharedID == nil ? "full sack with help" : "shared sack")
                }
                record(assist, assisted: true)
            }
            record(credit.playerID, assisted: credit.assistID != nil && (play.pass?.sackFinish?.sharedID != nil || credit.shared == true))
            switch play.kind {
            case .completion:
                if let support = play.pass?.catchPursuit?.supportTacklerID {
                    XCTAssertEqual(credit.playerID, support)
                    XCTAssertNotEqual(play.pass?.catchPursuit?.beatenDefenderID, credit.playerID)
                    seen.insert("second defender")
                } else if let block = play.pass?.screenBlock {
                    if block.sealed { XCTAssertNotEqual(credit.playerID, block.defenderID) }
                    seen.insert("screen")
                } else if play.pass?.target == .outlet {
                    seen.insert("outlet")
                } else { seen.insert("receiving") }
            case .run:
                if let motion = play.receiverMotion, motion.handoff {
                    XCTAssertEqual(credit.playerID, motion.finisherID)
                    let first = try XCTUnwrap(motion.firstContact)
                    XCTAssertEqual(first.defenderID == credit.playerID, !first.escaped)
                } else if let stop = play.runRead?.openStop {
                    XCTAssertEqual(credit.playerID, stop.defenderID)
                    XCTAssertEqual(play.ranOutOfBounds == true, stop.forcedOut)
                    if stop.forcedOut { XCTAssertNil(credit.assistID) }
                } else if let first = play.firstRunContact, !first.escaped {
                    XCTAssertEqual(first.defenderID, credit.playerID)
                } else {
                    // A runner who broke the first tackle, or got into the open, was finished by someone else (#373).
                    XCTAssertNotEqual(play.firstRunContact?.defenderID, credit.playerID)
                    if play.firstRunContact?.escaped == true { seen.insert("escaped first contact") }
                }
                seen.insert("run")
            case .scramble: seen.insert("scramble")
            case .punt:
                XCTAssertNotNil(play.returnerID)
                XCTAssertNil(play.puntFairCatch)
                XCTAssertNil(play.puntChart?.muff)
                XCTAssertEqual(credit.playerID, play.puntStopID ?? play.puntChart?.returnTacklerID)
                XCTAssertEqual(play.puntStopID != nil, try XCTUnwrap(play.returnYards) < 10)
                seen.insert("punt")
            case .interception:
                let run = try XCTUnwrap(play.interceptionRun)
                XCTAssertTrue([.tackled, .touchback, .momentum].contains(run.finish))
                XCTAssertEqual(credit.playerID, run.pursuerID)
                XCTAssertNotEqual(credit.playerID, play.defenderID)
                XCTAssertNil(credit.assistID)
                seen.insert("interception return")
            case .sack: XCTAssertEqual(play.pass?.sackFinish?.firstID, credit.playerID)
            case .kickoff:
                XCTAssertEqual(credit.playerID, play.kickoffTacklerID)
                XCTAssertEqual(credit.assistID, play.kickoffAssistID)
                seen.insert("kickoff")
            default: XCTFail("A player was credited on an ineligible outcome")
            }
        }
        XCTAssertEqual(book.players.compactMapValues(\.recordedTackles), observed)
        return observed
    }

    func testRecordedTacklesFollowTheLiveFinishAndReconcileToTheGameAndPlayerFile() throws {
        let clubs = Career(seed: 64513).clubs
        var seen = Set<String>()
        for fixture in 0..<80 {
            var game = try FootballGame(home: clubs[fixture % 32], away: clubs[(fixture + 7) % 32],
                                        seed: UInt64(1_086_230 + fixture))
            let book = game.finish()
            let observed = try reconcile(book, seen: &seen)
            if fixture == 0 {
                let game = Fixture(id: 23, week: 3, home: book.homeID, away: book.awayID)
                let roster = Set(clubs[book.homeID].players.map(\.id))
                let dated = try XCTUnwrap(LeagueGameStats(book, year: 2032, fixture: game, homeRoster: roster))
                let reopened = try PropertyListDecoder().decode(LeagueGameStats.self, from: PropertyListEncoder().encode(dated))
                for (id, tackles) in observed {
                    let player = try XCTUnwrap(reopened.contribution(for: id, stat: nil, position: nil))
                    let facts = player.gameFacts(for: nil).filter { $0.label.hasPrefix("Recorded") }
                    XCTAssertEqual(facts.map(\.label), tackles.statFacts.map(\.label))
                    XCTAssertEqual(facts.map(\.value), tackles.statFacts.map(\.value))
                }
            }
            if let (id, line) = book.players.first(where: { ($0.value.recordedTackles?.solo ?? 0) > 0 }) {
                var season = PlayerLine()
                season.add(line)
                season.add(PlayerLine())
                XCTAssertEqual(season.recordedTackles, observed[id])
                XCTAssertFalse(season.recordedTackles?.facts.isEmpty ?? true)
            }
        }
        // A tackle on an end-zone interception is too rare to rely on in these games. Find one near the goal
        // line and give it the same checks. The search cannot stand in for any other finish.
        let rare = "interception return"
        XCTAssertEqual(seen.subtracting([rare]), ["sideline", "escaped first contact", "full sack with help", "shared sack",
                                                   "reception with help", "screen with help", "second defender", "screen", "outlet", "receiving", "run", "scramble", "punt",
                                                   "kickoff", "kickoff with help"])
        var found = Set<String>()
        for seed in 1...10_000 where !found.contains(rare) {
            let home = clubs[seed % 32]
            var drive = try FootballGame(home: home, away: clubs[(seed + 1) % 32], seed: UInt64(seed),
                                         regulationQuarter: 2, seconds: 700, homeDriveAt: 70, homeTimeouts: 3)
            for _ in 0..<8 {
                guard let play = drive.advance(), play.offenseID == home.id else { break }
                guard play.interceptionRun?.pursuerID != nil else { continue }
                _ = try reconcile(drive.record, seen: &found)
                break
            }
        }
        XCTAssertTrue(found.contains(rare))
    }

    func testAnOlderBreakupRunContactOrPuntDoesNotCreateANewTackleWhenTheGamebookLoads() throws {
        var punt = PlayEvent(id: 1, quarter: 3, seconds: 650, offenseID: 0, down: 4, toGo: 5,
                             spot: 25, kind: .punt, yards: 45)
        punt.puntStopID = 44
        punt.returnerID = 122
        punt.returnYards = 4
        let oldData = try PropertyListEncoder().encode(punt)
        let oldPlay = try PropertyListDecoder().decode(PlayEvent.self, from: oldData)
        XCTAssertNil(oldPlay.tackle)
        var book = GameRecord(homeID: 0, awayID: 1)
        book.append(oldPlay)
        XCTAssertNil(book.players[44]?.recordedTackles)
        XCTAssertEqual(book.players[44]?.puntStops, 1)

        // A stale credit cannot survive a scoring terminal outcome.
        var score = oldPlay
        score.tackle = TackleCredit(playerID: 44)
        score.points = 6
        book.append(score)
        XCTAssertNil(book.players[44]?.recordedTackles)

        var line = PlayerLine()
        line.snaps = 34 // An older season row with no tackle chart.
        let oldLine = try PropertyListDecoder().decode(PlayerLine.self, from: PropertyListEncoder().encode(line))
        XCTAssertNil(oldLine.recordedTackles)
        line.recordTackle(.solo)
        line.add(oldLine)
        XCTAssertEqual(line.recordedTackles?.facts, ["Recorded tackles · 1 · 1 solo"])
    }
}
