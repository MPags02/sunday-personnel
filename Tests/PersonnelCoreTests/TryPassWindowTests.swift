import Foundation
import XCTest
@testable import PersonnelCore

final class TryPassWindowTests: XCTestCase {
    func testConversionChartCreditsTheActualUntimedOutcomeAndNeverCreatesScrimmageStats() throws {
        let clubs = Career(seed: 64511).clubs
        let offense = try AvailableRoster(clubs[0]), defense = try AvailableRoster(clubs[1])
        let names = Dictionary(uniqueKeysWithValues: (clubs[0].players + clubs[1].players).map { ($0.id, $0.name) })
        var outcomes = Set<TryPassRecord.Result>(), sawOutlet = false, sawRun = false
        for seed in 1...1800 {
            var draw = RandomSource(seed: UInt64(seed))
            let matchup = Conversion.GoalLineMatchup(scoring: offense, defending: defense, quarter: 4,
                                                     seconds: 125, margin: -2, wear: [:], draw: &draw)
            let ball = draw.unit()
            var event = PlayEvent(id: 14, quarter: 4, seconds: 128, offenseID: 0, down: 1, toGo: 6,
                                  spot: 94, kind: .run, yards: 6)
            event.scoringTeam = clubs[0].id
            event.points = 6
            Conversion.twoPoints(&event, matchup: matchup, defending: defense, result: ball, draw: &draw)
            let attempt = try XCTUnwrap(event.scrimmageTry)
            guard let chart = attempt.passWindow else {
                XCTAssertNil(attempt.passerID)
                XCTAssertEqual(attempt.finisherID, matchup.formation.back.id)
                XCTAssertEqual(event.points, ball < matchup.rushChance ? 8 : 6)
                sawRun = true
                continue
            }
            let first = outcomes.insert(chart.result).inserted
            if chart.nextRead {
                XCTAssertNotNil(matchup.pass.outlet)
                XCTAssertEqual(attempt.finisherID, matchup.formation.back.id)
                XCTAssertNotEqual(attempt.finisherID, chart.primaryID)
                sawOutlet = true
            }
            if !first { continue }
            let lostBeforeTarget = chart.result == .sacked || chart.result == .discarded
            XCTAssertEqual(attempt.finisherID == nil, lostBeforeTarget)
            XCTAssertEqual(chart.airYards == nil, lostBeforeTarget)
            XCTAssertEqual(chart.route == nil, lostBeforeTarget)
            XCTAssertEqual(chart.defenderID == nil, lostBeforeTarget)
            if lostBeforeTarget {
                let rusher = try XCTUnwrap(chart.rusherID), blocker = try XCTUnwrap(chart.blockerID)
                XCTAssertTrue(attempt.defense.contains(rusher))
                XCTAssertTrue(attempt.offense.contains(blocker))
            } else {
                XCTAssertTrue(attempt.offense.contains(try XCTUnwrap(attempt.finisherID)))
                XCTAssertTrue(attempt.defense.contains(try XCTUnwrap(chart.defenderID)))
                XCTAssertLessThanOrEqual(try XCTUnwrap(chart.airYards), 12)
            }
            if chart.result == .stopped { XCTAssertLessThan(try XCTUnwrap(chart.airYards), 2) }
            if chart.result == .intercepted { XCTAssertEqual(chart.defenderID, attempt.interceptedBy) }
            XCTAssertEqual(event.points, chart.result == .caught ? 8 : 6)
            let copy = try JSONDecoder().decode(PlayEvent.self, from: JSONEncoder().encode(event))
            XCTAssertEqual(copy.scrimmageTry, attempt)
            let details = copy.film(name: { names[$0]! }).chart
            XCTAssertTrue(details.contains { $0.label == "Try pass" && $0.value.contains(chart.result.rawValue) })
            XCTAssertEqual(details.contains { $0.label == "Try target" || $0.label == "Try outlet" }, !lostBeforeTarget)
            var book = GameRecord(homeID: 0, awayID: 1)
            book.append(copy)
            XCTAssertEqual(book.players.values.reduce(0) { $0 + $1.attempts + $1.sacksTaken + $1.targets }, 0)
            if outcomes.count == 6 && sawRun && sawOutlet { break }
        }
        XCTAssertEqual(outcomes.count, 6)
        XCTAssertTrue(sawRun && sawOutlet)
    }

    func testWideoutAndBackCanEachCatchTheBallAndBeStoppedAtTheFrontPylon() throws {
        let clubs = Career(seed: 64511).clubs
        let offense = try AvailableRoster(clubs[0]), defense = try AvailableRoster(clubs[1])
        var stopped = Set<Position>()
        for sample in 1...3000 {
            var draw = RandomSource(seed: UInt64(sample))
            let matchup = Conversion.GoalLineMatchup(scoring: offense, defending: defense, quarter: 4,
                seconds: 220, margin: -2, wear: [:], draw: &draw)
            let chart = matchup.pass.resolve(ball: 0.10, draw: &draw)
            guard chart.result == .stopped, let read = chart.read else { continue }
            XCTAssertLessThan(read.air, 2)
            XCTAssertEqual(read.route, .flat)
            stopped.insert(read.receiver.position)
            if stopped.contains(.wr) && stopped.contains(.rb) { break }
        }
        XCTAssertTrue(stopped.contains(.wr))
        XCTAssertTrue(stopped.contains(.rb))
    }

    func testOldTargetedTryCanBeReadWithoutGuessingRoutePressureOrDepth() throws {
        let old = ScrimmageTry(offense: [11, 15], defense: [21], personnel: ScrimmagePersonnel(twoTightEnds: false, nickel: false),
                               passerID: 11, finisherID: 15, interceptedBy: nil)
        let decoded = try JSONDecoder().decode(ScrimmageTry.self, from: JSONEncoder().encode(old))
        XCTAssertEqual(decoded.finisherID, 15)
        XCTAssertEqual(decoded.passerID, 11)
        XCTAssertNil(decoded.passWindow)
    }
}
