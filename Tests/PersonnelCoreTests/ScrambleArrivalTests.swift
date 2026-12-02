import Foundation
import XCTest
@testable import PersonnelCore

/// A high safety reaching a scrambling quarterback is charted apart from the tackle. Arrival never
/// changes the run: the underneath stop, a slide, a miss, the sideline or a score still decide it.
final class ScrambleArrivalTests: XCTestCase {
    func testAnEarlierSafetyIsChartedWithoutTakingTheUnderneathStop() throws {
        let league = Career(seed: 616121)
        let offense = league.clubs[23], defense = league.clubs[28]
        let qb = try XCTUnwrap(offense.depth(at: .qb).first)
        let receiver = try XCTUnwrap(offense.depth(at: .wr).first)
        let outlet = try XCTUnwrap(offense.depth(at: .te).first)
        let underneath = try XCTUnwrap(defense.depth(at: .lb).first)
        let corner = try XCTUnwrap(defense.depth(at: .cb).first)
        let safety = try XCTUnwrap(defense.depth(at: .s).first)
        var match = PassMatchup(quarterback: qb, receiver: receiver, outlet: outlet, protection: 74,
            rush: 68, coverage: 75, attack: .spread, shell: .quarters, yardsToGoal: 6, holdsOutlet: false)
        match.duties = CoverageDuties(short: corner, deep: corner, outlet: underneath)
        match.outletAlignment = .outside
        match.scrambleSide = ScrambleCoverageSide(receiverIDs: [], safetyID: safety.id, backfieldID: -1)
        let lane = QuarterbackEscape(interiorFirst: false, edge: 4.8, inside: 6.3, extra: .infinity,
                                     pressure: 3.1, matchup: match, firstRusher: nil)
        var seen = Set<String>()
        for down in [1, 2] {
            let situation = ScrambleSituation(down: down, distance: 6, mustKeepGoing: false)
            for number in 0..<2048 {
                let seed = UInt64(number)
                let pursuit = try XCTUnwrap(GoalLineScramblePursuit(matchup: match, lane: .interior, qbDepth: 5.5,
                    firstRead: corner, firstDeep: false, cover: underneath, safety: safety, seed: seed))
                var first: Int?, met: Int?, arrival: (yards: Int, underneath: Int?)?
                let run = lane.gain(qb: qb, cover: underneath, safety: safety, shell: .quarters, distanceToGoal: 6,
                    situation: situation, goalPursuit: pursuit, seed: seed, onCover: { met = $0 },
                    onSafetyArrival: { arrival = ($0, $1) }, onFirstTackle: { first = $0 })
                // Without the safety the underneath result is the same. The safety only adds a chart line,
                // or his own finish once the quarterback has beaten the underneath defender.
                var withoutFirst: Int?
                let alone = lane.gain(qb: qb, cover: underneath, safety: nil, shell: .quarters, distanceToGoal: 6,
                    situation: situation, goalPursuit: pursuit, seed: seed, onFirstTackle: { withoutFirst = $0 })
                guard let arrival else {
                    XCTAssertNotEqual(run.tackler, safety.id, "A safety who never reached him cannot finish him.")
                    continue
                }
                XCTAssertLessThanOrEqual(arrival.yards, run.yards, "He reached the quarterback before the run ended.")
                XCTAssertGreaterThanOrEqual(arrival.yards, 1)
                if let held = arrival.underneath {
                    // The underneath defender held his pursuit. Arriving first does not take his stop away.
                    XCTAssertEqual(held, met)
                    XCTAssertEqual(run.yards, alone.yards)
                    XCTAssertEqual(run.slid, alone.slid)
                    XCTAssertEqual(first, withoutFirst)
                    XCTAssertNil(run.tackler)
                    XCTAssertEqual(arrival.yards, pursuit.high)
                    XCTAssertLessThanOrEqual(arrival.yards, held)
                    if run.yards == 6 { seen.insert("arrived, then he scored") }
                    else if run.slid { seen.insert("arrived, then he slid") }
                    else if first == underneath.id { seen.insert(arrival.yards < held ? "arrived first, underneath stop" : "arrived together") }
                } else {
                    // The quarterback beat the underneath defender, and the safety met him in the open.
                    XCTAssertNil(first)
                    XCTAssertFalse(run.slid)
                    seen.insert(run.tackler == safety.id ? "safety tackle" : "safety missed")
                    if run.tackler == safety.id { XCTAssertEqual(run.yards, arrival.yards) }
                    else { XCTAssertGreaterThan(run.yards, arrival.yards) }
                }
            }
        }
        XCTAssertTrue(seen.isSuperset(of: ["arrived first, underneath stop", "arrived, then he scored", "safety tackle", "safety missed"]),
                      "\(seen)")
    }

    func testLiveArrivalsReachTheFilmAndOlderTapeHasNone() throws {
        var charted = 0, finishedBySafety = 0, notFinishedBySafety = 0
        calendars: for calendar in [616121, 72251, 19842] {
            let league = Career(seed: UInt64(calendar))
            for fixture in league.schedule {
                var game = try FootballGame(home: league.clubs[fixture.home], away: league.clubs[fixture.away],
                                            seed: UInt64(calendar * 1000 + fixture.id))
                let book = game.finish()
                for event in book.events {
                    guard let pass = event.pass else { continue }
                    guard let arrival = pass.scrambleArrival else { continue }
                    XCTAssertEqual(pass.result, .scrambled)
                    XCTAssertTrue(event.defensiveUnit.contains(arrival.safetyID))
                    XCTAssertLessThanOrEqual(arrival.yards, pass.yards)
                    if let underneath = arrival.underneathYards { XCTAssertGreaterThanOrEqual(underneath, arrival.yards) }
                    let chart = event.film(name: { "#\($0)" }).chart
                    XCTAssertEqual(chart.filter { $0.label == "Safety arrival" }.count, 1)
                    XCTAssertTrue(chart.first { $0.label == "Safety arrival" }?.value.hasPrefix("#\(arrival.safetyID) · \(arrival.yards) yd") == true)
                    if event.tackle?.playerID == arrival.safetyID { finishedBySafety += 1 } else { notFinishedBySafety += 1 }
                    let filed = try JSONDecoder().decode(PlayEvent.self, from: JSONEncoder().encode(event))
                    XCTAssertEqual(filed, event)
                    var older = event
                    older.pass?.scrambleArrival = nil
                    let reopened = try PropertyListDecoder().decode(PlayEvent.self, from: PropertyListEncoder().encode(older))
                    XCTAssertNil(reopened.pass?.scrambleArrival)
                    XCTAssertFalse(reopened.film(name: { "#\($0)" }).chart.contains { $0.label == "Safety arrival" })
                    charted += 1
                }
                if finishedBySafety > 0 && notFinishedBySafety > 0 && charted > 20 { break calendars }
            }
        }
        XCTAssertGreaterThan(finishedBySafety, 0)
        XCTAssertGreaterThan(notFinishedBySafety, 0, "Reaching the quarterback is not the same as finishing him.")
    }
}
