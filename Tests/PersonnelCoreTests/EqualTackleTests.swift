import Foundation
import XCTest
@testable import PersonnelCore

/// A run or reception stopped by two defenders is either an equal tackle (two assists) or a
/// primary tackle with help. The difference is the work each did, not how close they stood.
final class EqualTackleTests: XCTestCase {
    private func players() -> [Athlete] { Career(seed: 64513).clubs.flatMap(\.players) }

    /// Simultaneous and staggered arrivals at the same held runner, and one who arrives after he is down.
    func testTheSecondDefenderSharesOnlyByJoiningInTimeToDoEqualWork() throws {
        let all = players()
        let back = try XCTUnwrap(all.first { $0.position == .rb })
        let first = try XCTUnwrap(all.first { $0.position == .lb })
        let helper = try XCTUnwrap(all.first { $0.position == .s && $0.id != first.id })
        let drive = try XCTUnwrap(HeldRunDrive(soloTravel: 3, entrySpeed: 6, runner: back, tackler: first, tired: 0))

        // The first tackler's hit and grip are his alone, so a partner can never do all of it.
        let together = drive.share(at: 0, by: helper, leverage: 1)
        XCTAssertLessThan(together, drive.pace / drive.entrySpeed)
        XCTAssertTrue(drive.equal(at: 0, by: helper, leverage: 1), "Hitting him together is an equal tackle.")

        // Every moment later he arrives, he has less of the runner left to stop.
        var previous = together
        for step in 1...20 {
            let time = drive.untilDown * Double(step) / 21
            let share = drive.share(at: time, by: helper, leverage: 1)
            XCTAssertLessThan(share, previous)
            previous = share
        }
        let late = drive.untilDown * 0.8
        XCTAssertFalse(drive.equal(at: late, by: helper, leverage: 1), "A late hand on a runner who is going down helps.")
        XCTAssertEqual(drive.share(at: drive.untilDown + 0.1, by: helper, leverage: 1), 0, "He was already down.")
        // Squaring him up does more than riding the wrap from behind.
        XCTAssertGreaterThan(drive.share(at: 0, by: helper, leverage: 1), drive.share(at: 0, by: helper, leverage: 0))
        XCTAssertEqual(HeldRunDrive.equalShare, 0.30, "The same line splits a sack between two rushers.")
    }

    /// A defender already at the receiver when he is held was skipped before. Now he joins the wrap,
    /// and whether he shares it depends on the work he does.
    func testADefenderAlreadyAtTheHeldReceiverJoinsTheTackle() throws {
        let all = players()
        let receiver = try XCTUnwrap(all.first { $0.position == .wr })
        let first = try XCTUnwrap(all.first { $0.position == .cb })
        let linebacker = try XCTUnwrap(all.first { $0.position == .lb })
        let catchPoint = ThrowGeometry(depthBehindLine: 7, lateralDistance: 10, airYards: 8)
        func help(_ pursuer: ReceptionPursuer, yards: Int, seed: UInt64) -> (id: Int, shared: Bool)? {
            ReceptionHelpAssignments(pursuers: [pursuer], leftReceivers: [], backID: -1)
                .helper(receiver: receiver, primary: first, geometry: catchPoint, flight: 0.6, yardsAfterCatch: yards,
                        safety: nil, alignment: .outside, shell: .quarters, release: 2.4, seed: seed)
        }
        // On the catch point, and a few yards upfield of it, as the receiver turns.
        let atTheCatch = ReceptionPursuer(defender: linebacker, width: 10, depth: 8.5)
        let trailing = ReceptionPursuer(defender: linebacker, width: 16, depth: 4)
        var sharedAtCatch = 0, joinedAtCatch = 0, sharedTrailing = 0, joinedTrailing = 0
        for seed in UInt64(0)..<400 {
            for yards in 2...8 {
                if let credit = help(atTheCatch, yards: yards, seed: seed) {
                    XCTAssertEqual(credit.id, linebacker.id)
                    joinedAtCatch += 1
                    sharedAtCatch += credit.shared ? 1 : 0
                }
                if let credit = help(trailing, yards: yards, seed: seed) {
                    joinedTrailing += 1
                    sharedTrailing += credit.shared ? 1 : 0
                }
            }
        }
        XCTAssertGreaterThan(joinedAtCatch, 400 * 7 / 2, "Standing at the catch, he can join nearly every held receiver.")
        XCTAssertGreaterThan(sharedAtCatch, 0)
        XCTAssertLessThan(sharedAtCatch, joinedAtCatch, "Proximity alone does not decide an equal tackle.")
        XCTAssertGreaterThan(joinedTrailing, 0)
        XCTAssertLessThan(Double(sharedTrailing) / Double(joinedTrailing), Double(sharedAtCatch) / Double(joinedAtCatch))
    }

    /// One coming from downfield meets the receiver square. One chasing from behind rides the wrap.
    func testLeverageFollowsTheDirectionHeComesFrom() throws {
        let linebacker = try XCTUnwrap(players().first { $0.position == .lb })
        func from(width: Double, depth: Double) -> Double {
            ReceptionHelpAssignments.leverage(ReceptionPursuer(defender: linebacker, width: width, depth: depth), width: 0, depth: 10)
        }
        XCTAssertEqual(from(width: 0, depth: 20), 1, accuracy: 1e-9)
        XCTAssertEqual(from(width: 8, depth: 10), 0.5, accuracy: 1e-9)
        XCTAssertEqual(from(width: 0, depth: 2), 0, accuracy: 1e-9)
        XCTAssertEqual(from(width: 0.1, depth: 10.1), 0.5, "Already on him, he has no approach to speak of.")
    }

    /// Live shared and helped finishes reach the gamebook, the box score, the season and career lines,
    /// and an older play with no flag keeps the primary tackle it always recorded.
    func testLiveEqualTacklesReachEveryRecordAndOlderFilmKeepsItsPrimaryTackle() throws {
        let clubs = Career(seed: 64513).clubs
        var seen = Set<String>()
        var career = PlayerLine()
        for fixture in 0..<40 where seen.count < 4 {
            var game = try FootballGame(home: clubs[fixture % 32], away: clubs[(fixture + 5) % 32], seed: 51_000 + UInt64(fixture))
            let book = game.finish()
            var expected = [Int: TackleLine]()
            for play in book.events where play.tackleEligible {
                guard let credit = play.tackle else { continue }
                guard let helper = credit.assistID else { continue }
                guard [.run, .completion].contains(play.kind) else { continue }
                let shared = try XCTUnwrap(credit.shared, "A live run or catch with help says whether it was shared.")
                seen.insert("\(play.kind == .run ? "run" : "reception") \(shared ? "shared" : "with help")")
                let film = play.film(name: { "#\($0)" })
                let facts = film.chart + film.credits
                if play.kind == .completion {
                    XCTAssertEqual(facts.filter { $0.label == "Shared tackle" }.map(\.value),
                                   shared ? ["#\(credit.playerID) and #\(helper)"] : [])
                    XCTAssertEqual(facts.filter { $0.label == "Tackle assist" }.map(\.value), shared ? [] : ["#\(helper)"])
                } else {
                    let line = facts.first { $0.value.hasPrefix("#\(credit.playerID)") && $0.value.contains("#\(helper)") }
                    XCTAssertTrue(line?.value.contains(shared ? "shared with #\(helper)" : "assisted by #\(helper)") == true)
                }
                // The same play on older film, before the distinction, records a primary tackle with help.
                var older = play
                older.tackle?.shared = nil
                let reopened = try PropertyListDecoder().decode(PlayEvent.self, from: PropertyListEncoder().encode(older))
                XCTAssertNil(reopened.tackle?.shared)
                var oldBook = GameRecord(homeID: book.homeID, awayID: book.awayID)
                oldBook.append(reopened)
                XCTAssertEqual(oldBook.players[credit.playerID]?.recordedTackles?.withAssist, 1)
                XCTAssertEqual(oldBook.players[helper]?.recordedTackles?.assists, 1)
                var newBook = GameRecord(homeID: book.homeID, awayID: book.awayID)
                newBook.append(play)
                XCTAssertEqual(newBook.players[credit.playerID]?.recordedTackles?.withAssist, shared ? 0 : 1)
                XCTAssertEqual(newBook.players[credit.playerID]?.recordedTackles?.assists, shared ? 1 : 0)
                XCTAssertEqual(newBook.players[helper]?.recordedTackles?.assists, 1)
            }
            // Every recorded tackle adds up to the box score, and the box score reopens unchanged.
            for play in book.events where play.tackleEligible {
                guard let credit = play.tackle, ![.punt, .kickoff].contains(play.kind) else { continue }
                let equal = credit.assistID != nil && (credit.shared == true || play.pass?.sackFinish?.sharedID == credit.assistID)
                if let helper = credit.assistID { expected[helper, default: TackleLine()].assists += 1 }
                if equal { expected[credit.playerID, default: TackleLine()].assists += 1 }
                else if credit.assistID != nil { expected[credit.playerID, default: TackleLine()].withAssist += 1 }
                else { expected[credit.playerID, default: TackleLine()].solo += 1 }
            }
            for (id, line) in expected {
                let box = try XCTUnwrap(book.players[id]?.recordedTackles)
                XCTAssertEqual([box.solo, box.withAssist, box.assists], [line.solo, line.withAssist, line.assists])
            }
            XCTAssertEqual(book.through(book.events.count), book)
            let reopened = try PropertyListDecoder().decode(GameRecord.self, from: PropertyListEncoder().encode(book))
            XCTAssertEqual(reopened, book)
            if let (_, line) = book.players.first(where: { ($0.value.recordedTackles?.assists ?? 0) > 0 }) {
                let before = career.recordedTackles?.assists ?? 0
                career.add(line)
                XCTAssertEqual(career.recordedTackles?.assists, before + (line.recordedTackles?.assists ?? 0))
            }
        }
        XCTAssertEqual(seen, ["run shared", "run with help", "reception shared", "reception with help"])
    }
}
