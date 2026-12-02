import Foundation
import XCTest
@testable import PersonnelCore

final class ScreenFinisherTests: XCTestCase {
    /// Replays each screen with and without the chasing defenders. Following the next defender may only
    /// name who finished an escape. The catch, the yards and the missed first tackle stay identical.
    func testTheNextDefenderOnlyNamesWhoFinishedAScreenEscape() throws {
        let clubs = Career(seed: 64513).clubs
        var finished = Set<ScreenKind>(), longFinishes = 0, unreachable = 0
        for fixture in 0..<120 {
            let home = fixture % 32, away = (home + 3 + fixture / 32) % 32
            var game = try FootballGame(home: clubs[home], away: clubs[away], seed: 91_000 + UInt64(fixture))
            game.observePass = { _, _, matchup, seed in
                guard let screen = matchup.screen else { return }
                var alone = matchup
                alone.screen?.chasers = []
                var credit: TackleCredit?, control: TackleCredit?
                let played = Passing.resolve(matchup, seed: seed) { credit = $0 }
                let solo = Passing.resolve(alone, seed: seed) { control = $0 }
                XCTAssertEqual(played.result, solo.result)
                XCTAssertEqual(played.yards, solo.yards)
                XCTAssertEqual(played.screenBlock, solo.screenBlock)
                XCTAssertEqual(played.catchPursuit?.beatenDefenderID, solo.catchPursuit?.beatenDefenderID)
                XCTAssertNil(solo.catchPursuit?.supportTacklerID)
                guard credit != control else {
                    if played.catchPursuit?.beatenDefenderID != nil, played.yards < matchup.yardsToGoal { unreachable += 1 }
                    return
                }
                let finisher = try? XCTUnwrap(credit?.playerID)
                XCTAssertNil(control)
                XCTAssertNil(credit?.assistID)
                XCTAssertEqual(played.catchPursuit?.supportTacklerID, finisher)
                let beaten = played.catchPursuit?.beatenDefenderID
                XCTAssertNotNil(beaten)
                XCTAssertNotEqual(finisher, beaten)
                XCTAssertNotEqual(finisher, screen.force.id, "The force is either beaten or still engaged.")
                XCTAssertTrue(screen.chasers.contains { $0.player.id == finisher })
                XCTAssertLessThan(played.yards, matchup.yardsToGoal)
                if let kind = played.screen { finished.insert(kind) }
                if played.yards >= 20 { longFinishes += 1 }
            }
            for play in game.finish().events where play.pass?.screen != nil && play.kind == .completion {
                guard let pursuit = play.pass?.catchPursuit, let missed = pursuit.beatenDefenderID else { continue }
                XCTAssertTrue(play.defensiveUnit.contains(missed))
                let chart = play.film(name: String.init).chart
                XCTAssertTrue(chart.contains(FilmFact(label: "Missed tackle", value: String(missed))))
                if let stop = pursuit.supportTacklerID {
                    XCTAssertEqual(play.tackle, TackleCredit(playerID: stop))
                    XCTAssertTrue(play.defensiveUnit.contains(stop))
                    XCTAssertEqual(play.points, 0)
                    XCTAssertNotEqual(play.ranOutOfBounds, true)
                    XCTAssertTrue(chart.contains(FilmFact(label: "Pursuit tackle", value: String(stop))))
                } else if play.points == 0 && play.ranOutOfBounds != true {
                    XCTAssertNil(play.tackle)
                }
            }
        }
        XCTAssertEqual(finished, [.back, .tightEnd, .perimeter])
        XCTAssertGreaterThan(longFinishes, 0)
        XCTAssertGreaterThan(unreachable, 0, "A chaser who cannot get there is not credited.")
    }

    /// The chaser must be able to run to the spot where the receiver went down.
    func testOnlyAChaserWhoCanReachTheEndOfTheRunFinishesIt() throws {
        let club = Career(seed: 97).clubs[0]
        let receiver = club.depth(at: .wr)[0], escort = club.depth(at: .og)[0]
        let force = club.depth(at: .cb)[0], pursuit = club.depth(at: .s)[0]
        let nearSafety = ScreenChaser(player: club.depth(at: .s)[1], deep: true, sameSide: true)
        let farCorner = ScreenChaser(player: club.depth(at: .cb)[1], deep: false, sameSide: false)
        func finisher(_ chasers: [ScreenChaser], beaten: Athlete, contact: Int, yards: Int, seed: UInt64) -> Athlete? {
            let screen = ScreenPass(blocker: escort, force: force, pursuit: pursuit, kind: .perimeter, chasers: chasers)
            let run = ScreenPass.Run(yards: yards, tackler: nil, beaten: beaten, firstContact: contact)
            return screen.finisher(after: run, receiver: receiver, air: -2, release: 1.6, flight: 0.45, shell: .quarters, seed: seed)
        }
        let pursuitChaser = ScreenChaser(player: pursuit, deep: true, sameSide: true)
        var longStops = 0
        for seed in UInt64(1)...500 {
            // The force was beaten: the pursuit defender is next.
            if let next = finisher([pursuitChaser, nearSafety], beaten: force, contact: 2, yards: 26, seed: seed) {
                XCTAssertEqual(next.id, pursuit.id)
                longStops += 1
            }
            // The pursuit defender was beaten: the following defender is next, never the sealed force.
            let after = finisher([pursuitChaser, farCorner], beaten: pursuit, contact: 3, yards: 7, seed: seed)
            XCTAssertNil(after, "A corner across the field cannot reach a short escape.")
            XCTAssertNotEqual(finisher([pursuitChaser], beaten: pursuit, contact: 3, yards: 30, seed: seed)?.id, pursuit.id)
            // No escape, no chase.
            let held = ScreenPass(blocker: escort, force: force, pursuit: pursuit, kind: .perimeter, chasers: [pursuitChaser])
            XCTAssertNil(held.finisher(after: ScreenPass.Run(yards: 3, tackler: force.id), receiver: receiver, air: -2,
                                       release: 1.6, flight: 0.45, shell: .quarters, seed: seed))
        }
        XCTAssertGreaterThan(longStops, 0)
    }
}
