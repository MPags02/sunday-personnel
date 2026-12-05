import Foundation
import XCTest
@testable import PersonnelCore

final class OpenFieldChaseTests: XCTestCase {
    /// Replays each pass with and without the chasing defenders. Running a receiver down may only name
    /// who finished a run that beat every pursuit angle. The catch, yards and missed tackle stay identical.
    func testAChaserOnlyNamesWhoFinishedARunPastEveryAngle() throws {
        let clubs = Career(seed: 64513).clubs
        var finishes = Set<String>(), unreached = 0
        for fixture in 0..<120 {
            let home = fixture % 32, away = (home + 5 + fixture / 32) % 32
            var game = try FootballGame(home: clubs[home], away: clubs[away], seed: 47_000 + UInt64(fixture))
            game.observePass = { _, _, matchup, seed in
                var alone = matchup
                alone.openFieldChase = nil
                var credit: TackleCredit?, control: TackleCredit?
                let played = Passing.resolve(matchup, seed: seed) { credit = $0 }
                let solo = Passing.resolve(alone, seed: seed) { control = $0 }
                XCTAssertEqual(played, solo)
                guard credit != control else {
                    if played.result == .caught, played.screen == nil, played.catchPursuit?.beatenDefenderID != nil,
                       played.catchPursuit?.supportTacklerID == nil, played.yards < matchup.yardsToGoal { unreached += 1 }
                    return
                }
                XCTAssertNil(control)
                XCTAssertNil(credit?.assistID)
                XCTAssertNil(played.screen)
                XCTAssertNil(played.catchPursuit?.supportTacklerID)
                XCTAssertLessThan(played.yards, matchup.yardsToGoal)
                let finisher = credit?.playerID
                let beaten = played.catchPursuit?.beatenDefenderID
                XCTAssertNotNil(beaten)
                XCTAssertNotEqual(finisher, beaten)
                let chase = matchup.openFieldChase
                let deep = chase?.deep.contains { $0.player.id == finisher } == true
                let underneath = chase?.underneath.contains { $0.defender.id == finisher } == true
                XCTAssertTrue(deep || underneath)
                if let duties = matchup.duties {
                    XCTAssertFalse([duties.short.id, duties.outlet.id, matchup.blitz?.rusher.id].contains(finisher))
                }
                let path = played.target == .outlet || played.backReadAlignment == .backfield ? "flat" : "route"
                finishes.insert(path + (deep ? " by a safety" : " by an underneath defender"))
            }
            for play in game.finish().events where play.kind == .completion && play.pass?.screen == nil {
                guard let pursuit = play.pass?.catchPursuit, let missed = pursuit.beatenDefenderID,
                      pursuit.supportTacklerID == nil, let credit = play.tackle else { continue }
                XCTAssertNotEqual(credit.playerID, missed)
                XCTAssertTrue(play.tackleEligible)
                XCTAssertEqual(play.points, 0)
                let chart = play.film(name: String.init).chart
                XCTAssertTrue(chart.contains(FilmFact(label: "Missed tackle", value: String(missed))))
                let finish = play.ranOutOfBounds == true ? "Pushed out by" : "Tackle"
                if play.ranOutOfBounds == true { XCTAssertEqual(play.completionBoundary?.forcedBy, credit.playerID) }
                XCTAssertTrue(chart.contains(FilmFact(label: finish, value: String(credit.playerID))))
            }
        }
        XCTAssertTrue(finishes.isSuperset(of: ["route by a safety", "flat by a safety"]), "\(finishes)")
        XCTAssertGreaterThan(unreached, 0, "A run nobody can reach stays unnamed.")
    }

    /// Only a defender who can get to the end of the run in time finishes it. Speed decides close races.
    func testOnlyAChaserWhoReachesTheEndSpotInTimeFinishes() throws {
        let players = Career(seed: 64513).clubs.flatMap(\.players)
        var fast = try XCTUnwrap(players.first { $0.position == .wr }), slow = fast
        fast.skills.speed = 95
        slow.skills.speed = 50
        let safety = try XCTUnwrap(players.first { $0.position == .s })
        let linebacker = try XCTUnwrap(players.first { $0.position == .lb })
        let catchPoint = ThrowGeometry(depthBehindLine: 7, lateralDistance: 10, airYards: 12)
        // A linebacker left under a deep throw has to chase from behind the catch.
        let trailing = ReceptionPursuer(defender: linebacker, width: 11, depth: 10)
        let chase = OpenFieldChase(deep: [.init(player: safety, left: false)], underneath: [trailing],
                                   leftReceivers: [], backID: -1)
        func finisher(_ receiver: Athlete, yards: Int, excluded: Set<Int> = [], seed: UInt64) -> Int? {
            chase.finisher(receiver: receiver, excluded: excluded, geometry: catchPoint, flight: 0.8, firstContact: 2,
                           yardsAfterCatch: yards, shell: .quarters, release: 2.4, seed: seed)?.id
        }
        var safetyStops = 0, slowCaught = 0, fastCaught = 0
        for seed in UInt64(1)...300 {
            if finisher(slow, yards: 30, seed: seed) == safety.id { safetyStops += 1 }
            XCTAssertNotEqual(finisher(slow, yards: 30, excluded: [safety.id], seed: seed), safety.id)
            XCTAssertNil(finisher(slow, yards: 30, excluded: [safety.id, linebacker.id], seed: seed))
        }
        // The trailing linebacker has no random landmark, so compare whole races of every length.
        for yards in 3...45 {
            if finisher(slow, yards: yards, excluded: [safety.id], seed: 1) == linebacker.id { slowCaught += 1 }
            if finisher(fast, yards: yards, excluded: [safety.id], seed: 1) == linebacker.id { fastCaught += 1 }
        }
        XCTAssertGreaterThan(safetyStops, 0)
        XCTAssertGreaterThan(slowCaught, fastCaught, "A faster receiver outruns the same chaser more often.")
    }

    /// Near the goal line no chaser, after a route or a screen, starts deeper than the end line.
    func testChasersStartInsideTheEndLine() throws {
        let club = Career(seed: 97).clubs[0]
        let safety = club.depth(at: .s)[0], other = club.depth(at: .s)[1], corner = club.depth(at: .cb)[0]
        let escort = club.depth(at: .og)[0], force = club.depth(at: .cb)[1]
        var capped = 0
        for goal in [3, 8, 15] {
            for start in stride(from: 7.5, through: 16.0, by: 0.5) {
                let spot = OpenFieldChase.startSpot(safety, width: 4, startingDepth: start, dropSpeed: 4.3, release: 3.4,
                                                    yardsToGoal: goal, fromHigh: true)
                XCTAssertLessThanOrEqual(spot.depth, Double(goal + 10))
                if start + 3.05 * 4.3 > Double(goal + 10) {
                    capped += 1
                    XCTAssertEqual(spot.depthSpeed, 0, "He has stopped retreating at the end line.")
                }
            }
            let screen = ScreenPass(blocker: escort, force: force, pursuit: safety, kind: .perimeter,
                                    chasers: [ScreenChaser(player: safety, deep: true, sameSide: true),
                                              ScreenChaser(player: other, deep: true, sameSide: false),
                                              ScreenChaser(player: corner, deep: false, sameSide: true)])
            for seed in UInt64(1)...300 {
                let run = ScreenPass.Run(yards: 5, tackler: nil, beaten: seed % 2 == 0 ? force : safety, firstContact: 1)
                let path = try XCTUnwrap(screen.chase(after: run, release: 3.4, shell: .quarters, seed: seed, yardsToGoal: goal))
                XCTAssertLessThanOrEqual(path.depth, Double(goal + 10))
            }
        }
        XCTAssertGreaterThan(capped, 0)
    }
}
