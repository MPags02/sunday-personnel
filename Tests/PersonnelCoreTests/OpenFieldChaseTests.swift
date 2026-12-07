import Foundation
import XCTest
@testable import PersonnelCore

final class OpenFieldChaseTests: XCTestCase {
    /// Replays each pass with and without the chasing defenders. Running a receiver down may only change
    /// who is named for a run that beat every pursuit angle. The catch, yards and missed tackle stay identical.
    func testAChaserOnlyNamesWhoFinishedARunPastEveryAngle() throws {
        let clubs = Career(seed: 64513).clubs
        var finishes = Set<String>(), lastResort = 0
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
                let stoppedEscape = played.result == .caught && played.screen == nil && played.catchPursuit?.beatenDefenderID != nil
                    && played.catchPursuit?.supportTacklerID == nil && played.yards < matchup.yardsToGoal
                // A stopped escape always names who stopped it, with or without the free chasers.
                if stoppedEscape {
                    XCTAssertNotNil(credit)
                    XCTAssertNotNil(control)
                }
                guard credit != control else {
                    // No free chaser could be named: whoever got there first from where the play left him was.
                    if stoppedEscape { lastResort += 1 }
                    return
                }
                XCTAssertTrue(stoppedEscape)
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
        XCTAssertGreaterThan(lastResort, 0, "A run with no free chaser still names whoever got there first.")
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

    /// A run that stopped short of the goal always names who stopped it: the finisher when one gets there in time,
    /// otherwise the pursuer nearest the end spot when the receiver reaches it. Only an empty pursuit names nobody.
    func testAStoppedRunAlwaysCreditsTheDefenderWhoReachesTheReceiver() throws {
        let players = Career(seed: 64513).clubs.flatMap(\.players)
        var slow = try XCTUnwrap(players.first { $0.position == .wr })
        slow.skills.speed = 50
        let safety = try XCTUnwrap(players.first { $0.position == .s })
        let linebacker = try XCTUnwrap(players.first { $0.position == .lb })
        let corner = try XCTUnwrap(players.first { $0.position == .cb })
        let catchPoint = ThrowGeometry(depthBehindLine: 7, lateralDistance: 10, airYards: 12)
        let trailing = ReceptionPursuer(defender: linebacker, width: 11, depth: 10)
        let far = ReceptionPursuer(defender: corner, width: -20, depth: 2)
        let chase = OpenFieldChase(deep: [.init(player: safety, left: false)], underneath: [trailing, far],
                                   leftReceivers: [], backID: -1)
        var inTime = 0, late = 0
        for seed in UInt64(1)...300 {
            for yards in [6, 18, 30, 45] {
                for excluded in [Set<Int>(), [safety.id], [safety.id, linebacker.id]] {
                    func ask(_ f: (Athlete, Set<Int>, ThrowGeometry, Double, Int, Int, Coverage, Double, UInt64) -> Athlete?) -> Athlete? {
                        f(slow, excluded, catchPoint, 0.8, 2, yards, .quarters, 2.4, seed)
                    }
                    let finisher = ask { chase.finisher(receiver: $0, excluded: $1, geometry: $2, flight: $3, firstContact: $4,
                                                        yardsAfterCatch: $5, shell: $6, release: $7, seed: $8) }
                    let stop = try XCTUnwrap(chase.tackler(receiver: slow, excluded: excluded, geometry: catchPoint, flight: 0.8,
                        firstContact: 2, yardsAfterCatch: yards, shell: .quarters, release: 2.4, seed: seed))
                    let tackler = stop.defender
                    XCTAssertFalse(excluded.contains(tackler.id))
                    // He is said to have got there in time exactly when he is the finisher.
                    XCTAssertEqual(stop.reached, finisher != nil)
                    if let finisher {
                        inTime += 1
                        XCTAssertEqual(tackler.id, finisher.id)
                    } else {
                        late += 1
                        // Nobody was there in time: the nearest pursuer at that moment gets there first.
                        let race = [(safety, safety.id), (linebacker, linebacker.id), (corner, corner.id)]
                            .filter { !excluded.contains($0.1) }.map(\.0.id)
                        XCTAssertTrue(race.contains(tackler.id))
                        if excluded == [safety.id] {
                            // Without the safety both pursuers start from fixed spots, so the nearest is known.
                            let clock = 0.8 + OpenFieldChase.runTime(receiver: slow, firstContact: 2, yardsAfterCatch: yards)
                            let gaps = [trailing, far].map { ($0.defender.id, $0.distanceAtArrival(width: 10, depth: Double(12 + yards), flight: clock)) }
                            XCTAssertEqual(tackler.id, gaps.min { $0.1 < $1.1 }?.0)
                        }
                    }
                }
            }
        }
        XCTAssertGreaterThan(inTime, 0)
        XCTAssertGreaterThan(late, 0)
        XCTAssertNil(chase.tackler(receiver: slow, excluded: [safety.id, linebacker.id, corner.id], geometry: catchPoint, flight: 0.8,
                                   firstContact: 2, yardsAfterCatch: 30, shell: .quarters, release: 2.4, seed: 1))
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
