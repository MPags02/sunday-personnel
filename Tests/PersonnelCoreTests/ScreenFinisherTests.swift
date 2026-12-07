import Foundation
import XCTest
@testable import PersonnelCore

final class ScreenFinisherTests: XCTestCase {
    /// Replays each screen with and without the chasing defenders. Following the next defender may only
    /// name who finished an escape. The catch, the yards and the missed first tackle stay identical.
    func testTheNextDefenderOnlyNamesWhoFinishedAScreenEscape() throws {
        let clubs = Career(seed: 64513).clubs
        var finished = Set<ScreenKind>(), longFinishes = 0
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
                let chaserIDs = Set(screen.chasers.map(\.player.id))
                let stoppedEscape = played.catchPursuit?.beatenDefenderID != nil && played.yards < matchup.yardsToGoal
                // Without chasers a stopped escape still names whoever got there first.
                if stoppedEscape {
                    let fallback = try? XCTUnwrap(solo.catchPursuit?.supportTacklerID, "A stopped screen escape names who stopped it.")
                    XCTAssertEqual(control?.playerID, fallback)
                } else {
                    XCTAssertNil(solo.catchPursuit?.supportTacklerID)
                }
                // Removing the chasers can also remove help on a held receiver, never the first tackler.
                guard stoppedEscape else { return }
                let finisher = try? XCTUnwrap(credit?.playerID)
                XCTAssertNil(credit?.assistID)
                XCTAssertEqual(played.catchPursuit?.supportTacklerID, finisher)
                let beaten = played.catchPursuit?.beatenDefenderID
                XCTAssertNotEqual(finisher, beaten)
                XCTAssertNotEqual(finisher, screen.force.id, "The force is either beaten or still engaged.")
                // The chaser ends it when one is left; otherwise whichever other defender gets there first does.
                let chaserLeft = screen.chasers.contains { $0.player.id != beaten && $0.player.id != screen.force.id }
                XCTAssertEqual(finisher.map(chaserIDs.contains), chaserLeft)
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
                    let finish = play.ranOutOfBounds == true ? "Pushed out by" : "Pursuit tackle"
                    if play.ranOutOfBounds == true { XCTAssertEqual(play.completionBoundary?.forcedBy, stop) }
                    XCTAssertTrue(chart.contains(FilmFact(label: finish, value: String(stop))))
                } else {
                    XCTAssertFalse(play.points == 0 && play.ranOutOfBounds != true, "A stopped, in-bounds escape names its tackler.")
                }
            }
        }
        XCTAssertEqual(finished, [.back, .tightEnd, .perimeter])
        XCTAssertGreaterThan(longFinishes, 0)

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

    /// A screen chase and a route chase run on one clock: the receiver's full speed is on the same
    /// scale as the chaser's, so a chaser only finishes a screen he could finish after a route.
    func testAScreenChaseUsesTheSameRunnerSpeedAsARouteChase() throws {
        let club = Career(seed: 97).clubs[0]
        let escort = club.depth(at: .og)[0], force = club.depth(at: .cb)[0], pursuit = club.depth(at: .s)[0]
        let chasers = [ScreenChaser(player: pursuit, deep: true, sameSide: true),
                       ScreenChaser(player: club.depth(at: .s)[1], deep: true, sameSide: false)]
        let screen = ScreenPass(blocker: escort, force: force, pursuit: pursuit, kind: .perimeter, chasers: chasers)
        var receiver = club.depth(at: .wr)[0]
        var finished = 0, unreached = 0
        for speed in [55.0, 75.0, 95.0] {
            receiver.skills.speed = speed
            for seed in UInt64(1)...300 {
                let run = ScreenPass.Run(yards: 8 + Int(seed % 30), tackler: nil, beaten: seed % 2 == 0 ? force : pursuit,
                                         firstContact: Int(seed % 4))
                let path = try XCTUnwrap(screen.chase(after: run, release: 1.6, shell: .quarters, seed: seed))
                let clock = 0.45 + OpenFieldChase.runTime(receiver: receiver, firstContact: run.firstContact,
                                                          yardsAfterCatch: run.yards)
                let reaches = path.distanceAtArrival(width: 0, depth: Double(run.yards - 2), flight: clock) <= 1
                let named = screen.finisher(after: run, receiver: receiver, air: -2, release: 1.6, flight: 0.45,
                                            shell: .quarters, seed: seed)
                XCTAssertEqual(named?.id, reaches ? path.defender.id : nil)
                if named == nil { unreached += 1 } else { finished += 1 }
            }
        }
        XCTAssertGreaterThan(finished, 0)
        XCTAssertGreaterThan(unreached, 0)
    }
}
