import Foundation
import XCTest
@testable import PersonnelCore

final class PuntPlacementTests: XCTestCase {
    func testTheCoachCanProtectFieldPositionOrKeepTheBallFromAnObservedReturner() {
        let club = Career(seed: 1904).clubs[0]
        let punter = club.depth(at: .p)[0], runner = club.depth(at: .wr)[0]
        func attempts(directional: Bool, returns: Double, lead: Bool = false) -> (out: Int, avoid: Int, protected: Int) {
            var out = 0, avoided = 0, protected = 0
            for seed in UInt64(0)..<2048 {
                let play = PuntPlacement.flight(punter: punter, returner: runner, gunnerSpeed: runner.skills.speed - 12,
                                                recentReturns: returns, distance: 47, spot: 30, directional: directional,
                                                protectingLead: lead, seed: seed)
                if play.chart.aim == .avoidReturn {
                    avoided += 1
                    XCTAssertEqual(play.chart.avoidedReturnerID, runner.id)
                } else { XCTAssertNil(play.chart.avoidedReturnerID) }
                if play.chart.aim == .protectLead { protected += 1 }
                if let yards = play.exit {
                    out += 1
                    XCTAssertTrue(play.chart.outOfBounds)
                    XCTAssertLessThanOrEqual(yards, 47)
                    XCTAssertLessThan(30 + yards, 100)
                } else { XCTAssertFalse(play.chart.outOfBounds) }
            }
            return (out, avoided, protected)
        }
        let middle = attempts(directional: false, returns: 0), directional = attempts(directional: true, returns: 0)
        let proven = attempts(directional: false, returns: 8), late = attempts(directional: false, returns: 0, lead: true)
        XCTAssertGreaterThan(directional.out, middle.out)
        XCTAssertGreaterThan(proven.avoid, middle.avoid)
        XCTAssertGreaterThan(proven.out, middle.out)
        XCTAssertEqual(middle.protected, 0)
        XCTAssertGreaterThan(late.protected, 0)
        XCTAssertGreaterThan(late.out, middle.out)
    }

    func testOnlyRecordedPuntReturnsInformTheOpponentsWeeklyReport() throws {
        var career = Career(seed: 4709)
        let rival = career.clubs[1], runner = rival.depth(at: .wr)[0].id
        var line = PlayerLine()
        line.returnYards = 500
        career.teamStatistics = [1: [runner: line]]
        XCTAssertNil(career.weeklyPlan(for: 0, against: 1).team.plan.opponentPuntReturns?[runner])
        line.returnBreakdown = ReturnBreakdown()
        line.returnBreakdown?.punts = ReturnLine(attempts: 20, yards: 340, touchdowns: 2)
        career.teamStatistics = [1: [runner: line]]
        // A coordinator who reads film well needs fewer returns to trust it (#258); an ordinary one shrinks with 12.
        let adaptation = career.staffMember(.special, club: 0).map { Double($0.adaptation) / 100 } ?? 0.70
        XCTAssertEqual(try XCTUnwrap(career.weeklyPlan(for: 0, against: 1).team.plan.opponentPuntReturns?[runner]),
                       140.0 / (20 + 12 * 0.70 / adaptation), accuracy: 1e-9)
    }

    func testUntouchedBoundaryKicksReconcileAfterReopeningWithNoReturnOrDowningCredit() throws {
        var single = PlayerLine()
        single.punting = PuntingLine()
        single.punting?.punts = 1
        single.punting?.placement = PuntPlacementLine(charted: 1, outOfBounds: 1)
        XCTAssertTrue(single.supportingFacts(at: .p).contains("1 out of bounds on 1 punt"))
        let clubs = Career(seed: 9200).clubs
        for seed in UInt64(1)...128 {
            var sim = try FootballGame(home: clubs[0], away: clubs[1], seed: seed)
            let book = sim.finish()
            let reopened = try PropertyListDecoder().decode(GameRecord.self, from: PropertyListEncoder().encode(book))
            var totals = [Int: (all: Int, out: Int)](), observedExit = false
            // A blocked punt (#336) never reached a placement.
            for (index, play) in reopened.events.enumerated() where play.kind == .punt && play.puntBlock == nil {
                let punter = try XCTUnwrap(play.carrierID), chart = try XCTUnwrap(play.puntChart)
                let placement = try XCTUnwrap(chart.placement)
                totals[punter, default: (0,0)].all += 1
                guard placement.outOfBounds else {continue}
                totals[punter, default: (0,0)].out += 1
                observedExit = true
                XCTAssertNil(play.returnerID); XCTAssertNil(play.returnYards); XCTAssertNil(play.puntFairCatch)
                XCTAssertNil(chart.muff)
                XCTAssertNil(chart.bounce)
                XCTAssertNil(chart.release)
                XCTAssertNil(play.puntStopID)
                XCTAssertNil(play.tackle)
                let receivingStart = 100 - play.spot - play.yards
                XCTAssertEqual(play.puntFieldPosition?.receivingSpot, receivingStart)
                XCTAssertEqual(play.puntFieldPosition?.netYards, play.yards)
                let film = play.film(name: String.init)
                XCTAssertTrue(film.result.hasPrefix("Punt · out of bounds"))
                XCTAssertTrue(film.chart.contains { $0.line == "Punt plan: " + placement.aim.rawValue })
                if let avoided = placement.avoidedReturnerID { XCTAssertEqual(avoided, play.defensiveUnit.first) }
                if index + 1 < reopened.events.count, reopened.events[index + 1].quarter == play.quarter {
                    let next = reopened.events[index + 1]
                    XCTAssertEqual(next.offenseID, chart.receivingClub)
                    XCTAssertEqual(next.down, 1)
                    XCTAssertEqual(next.spot, receivingStart)
                }
            }
            for (id, total) in totals {
                let line = try XCTUnwrap(reopened.players[id]?.punting)
                XCTAssertEqual(line.placement?.charted, total.all); XCTAssertEqual(line.placement?.outOfBounds, total.out)
                var older = PuntingLine()
                older.punts = 5; older.add(line)
                var combined = PlayerLine(); combined.punting = older
                let unit = total.all == 1 ? "punt" : "punts"
                XCTAssertTrue(combined.supportingFacts(at: .p).contains("\(total.out) out of bounds on \(total.all) charted \(unit)"))
            }
            if observedExit {return}
        }
        XCTFail("Expected a filed boundary punt")
    }
}
