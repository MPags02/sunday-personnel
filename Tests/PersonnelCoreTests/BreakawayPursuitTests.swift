import Foundation
import XCTest
@testable import PersonnelCore

final class BreakawayPursuitTests: XCTestCase {
    func testAnIndependentDefenderCanEndABreakawayAfterHeShedsTheOutsideBlock() throws {
        let clubs = Career(seed: 10862).clubs
        let attackers = try AvailableRoster(clubs[19]), defenders = try AvailableRoster(clubs[3])
        func group(withBlock grade: Double, runnerSpeed: Double? = nil) -> Formation {
            var unit = attackers.offensiveUnit(twoEnds: false, wear: [:])
            if let runnerSpeed { unit[1].skills.speed = runnerSpeed }
            for slot in 7...10 {
                unit[slot].skills.power = grade
                unit[slot].skills.technique = grade
            }
            return Formation(attackers: attackers, defenders: defenders, nickel: true, heavy: false,
                             targetDraw: 0.4, leftEdge: true, offensiveWear: [:], defensiveWear: [:], selectedOffense: unit)
        }
        let weak = group(withBlock: 42), strong = group(withBlock: 94)
        // The same pursuit can produce a cut, a clean stop or a catch from behind.
        // Exercise all three against runners with different closing speeds.
        let formations = [weak, strong, group(withBlock: 72, runnerSpeed: 52), group(withBlock: 72, runnerSpeed: 88)]
        var stoppedWeak = 0, stoppedStrong = 0, slots = Set<Int>(), exits = 0, redirected = 0, recovered = 0
        for repetition in 0..<2_000 {
            let seed = UInt64(repetition) &* 0xf5444e364e7abf49
            let hash = [-37.0 / 12, 0, 37.0 / 12][repetition % 3]
            func race(_ formation: Formation) -> BreakawayPursuit.Finish? {
                let read = RunRead(space: 0.95, zone: true, back: formation.back, draw: 0.77)
                return BreakawayPursuit.resolve(in: formation, zone: true, safetyDown: false, shell: .quarters, read: read,
                                         fatigue: 0, yardsToGoal: 69, seed: seed, projectedGain: 61, hashOffset: hash)
            }
            for (i, formation) in formations.enumerated() {
                guard let finish = race(formation), let stop = finish.stop else { continue }
                let slot = try XCTUnwrap(formation.defense.firstIndex(where: { $0.id == stop.defenderID }))
                XCTAssertTrue((6...10).contains(slot))
                XCTAssertTrue((1..<69).contains(finish.yards))
                if let mark = finish.firstContact?.yardsFromLine { XCTAssertLessThanOrEqual(mark, finish.yards) }
                if let redirect = stop.redirectedBy {
                    XCTAssertNotEqual(redirect, stop.defenderID)
                    XCTAssertTrue(formation.defense[6...10].contains(where: { $0.id == redirect }))
                    redirected += 1
                }
                if stop.forcedOut { exits += 1 }
                if stop.recoveredToTackle == true {
                    XCTAssertEqual(stop.forcedOut, false)
                    XCTAssertEqual(finish.firstContact?.escaped, true)
                    recovered += 1
                }
                slots.insert(slot)
                if (6...8).contains(slot) {
                    if i == 0 { stoppedWeak += 1 }
                    if i == 1 { stoppedStrong += 1 }
                }
            }
        }
        XCTAssertGreaterThan(stoppedWeak, stoppedStrong)
        XCTAssertTrue(slots.isSuperset(of: [6, 7, 8, 10]))
        XCTAssertGreaterThan(exits, 0)
        XCTAssertGreaterThan(redirected, 0)
        XCTAssertGreaterThan(recovered, 0)
    }

    func testAFilingDistinguishesAForcedBoundaryFromAFreeExitAndAnEarlierMiss() throws {
        let back = try XCTUnwrap(Career(seed: 10862).clubs[19].depth(at: .rb).first)
        var run = PlayEvent(id: 2, quarter: 4, seconds: 180, offenseID: 0, down: 1, toGo: 10, spot: 30, kind: .run, yards: 36)
        run.carrierID = back.id
        run.offensiveUnit = [back.id]
        run.defensiveUnit = [17, 22, 27]
        run.ranOutOfBounds = true
        run.runRead = RunRead(space: 0.94, zone: true, back: back, draw: 0.7)
        let historical = try JSONEncoder().encode(run)
        run.runRead?.openStop = OpenRunStop(defenderID: 22, forcedOut: true, redirectedBy: nil)
        run.finishTackleChart()
        XCTAssertNil(run.firstRunContact)
        XCTAssertEqual(run.tackle, TackleCredit(playerID: 22))
        XCTAssertEqual(try JSONDecoder().decode(PlayEvent.self, from: JSONEncoder().encode(run)), run)
        let forced = run.film(name: String.init)
        XCTAssertTrue(forced.credits.contains(FilmFact(label: "Forced out", value: "22")))
        XCTAssertFalse(forced.chart.contains(FilmFact(label: "Finish", value: "Out of bounds")))
        var filed = GameRecord(homeID: 0, awayID: 1)
        filed.append(run)
        XCTAssertEqual(filed.players[22]?.recordedTackles?.solo, 1)

        var old = try JSONDecoder().decode(PlayEvent.self, from: historical)
        old.finishTackleChart()
        XCTAssertNil(old.tackle)
        XCTAssertNil(old.runRead?.openStop)
        XCTAssertTrue(old.film(name: String.init).chart.contains(FilmFact(label: "Finish", value: "Out of bounds")))

        var inbounds = run
        inbounds.ranOutOfBounds = nil
        inbounds.runRead?.openStop = OpenRunStop(defenderID: 22, forcedOut: false, redirectedBy: 27)
        inbounds.runRead?.firstContact = RunRead.Contact(defenderID: 17, escaped: true, yardsFromLine: 13)
        inbounds.finishTackleChart()
        let cut = inbounds.film(name: String.init)
        XCTAssertTrue(cut.credits.contains(FilmFact(label: "Tackle", value: "22")))
        XCTAssertTrue(cut.chart.contains(FilmFact(label: "Forced cut", value: "27")))
        XCTAssertNil(inbounds.tackle?.assistID)
        XCTAssertEqual(inbounds.tackle?.playerID, 22)

        inbounds.runSupportID = 17
        inbounds.runRead?.openStop = OpenRunStop(defenderID: 22, forcedOut: false, redirectedBy: 17)
        let shared = inbounds.film(name: String.init, focus: .runSupport)
        let supportFacts = (shared.credits + shared.chart).filter { $0.value.hasPrefix("17") }
        XCTAssertEqual(supportFacts, [FilmFact(label: "Run support", value: "17 · forced the cut · tackle broken · 23 yd after")])

        for kind: PlayKind in [.fumble, .offensivePenalty, .kneel] {
            var invalid = run
            invalid.kind = kind
            invalid.finishTackleChart()
            XCTAssertNil(invalid.tackle)
        }
        var pushedOut = run
        pushedOut.kind = .completion
        pushedOut.completionBoundary = CompletionBoundary(catchDistanceTenths: 12, forcedBy: 22)
        pushedOut.tackle = TackleCredit(playerID: 22, assistID: 17)
        pushedOut.finishTackleChart()
        XCTAssertEqual(pushedOut.tackle, TackleCredit(playerID: 22))

        var voluntaryExit = pushedOut
        voluntaryExit.completionBoundary = CompletionBoundary(catchDistanceTenths: 12, forcedBy: nil)
        voluntaryExit.finishTackleChart()
        XCTAssertNil(voluntaryExit.tackle)
        var score = run
        score.points = 6
        score.finishTackleChart()
        XCTAssertNil(score.tackle)
        var wrongPlayer = run
        wrongPlayer.tackle = TackleCredit(playerID: 17)
        XCTAssertFalse(wrongPlayer.tackleEligible)
    }
}
