import XCTest
@testable import PersonnelCore

final class QuarterbackRunMarketTests: XCTestCase {
    private var passer: Athlete {
        Athlete(id: 990001, name: "Mobile passer", position: .qb, age: 27,
                skills: Skills(power: 82, speed: 92, technique: 83, awareness: 80, hands: 62, stamina: 82),
                style: Tendencies(vertical: 0.5, risk: 0.5, patience: 0.5))
    }

    private func film(keeps: RushProduction? = nil, scrambles: RushProduction? = nil) -> PlayerLine {
        var line = PlayerLine()
        line.snaps = 810
        line.attempts = 400
        line.passYards = 2_800
        line.sacksTaken = 24
        line.interceptions = 11
        var runs = RushUsage()
        if let keeps {
            runs.reads = 2 * keeps.carries
            runs.runs[.optionKeep] = keeps
        }
        if let scrambles { runs.runs[.scramble] = scrambles }
        line.rushes = (keeps?.carries ?? 0) + (scrambles?.carries ?? 0)
        line.rushYards = (keeps?.yards ?? 0) + (scrambles?.yards ?? 0)
        line.rushUsage = runs
        return line
    }

    private func read(_ line: PlayerLine, in team: GameClub, handoffs: RushProduction?) -> Valuation {
        let context = QuarterbackRunContext(passer: passer, club: team) { _ in
            var back = PlayerLine()
            guard let handoffs else { return back }
            var runs = RushUsage()
            runs.runs[.handoff] = handoffs
            back.rushUsage = runs
            return back
        }
        return Evaluation.value(passer, to: team, line: line, cap: LeagueMarket.standardCap, quarterbackRuns: context)
    }

    func testScramblesAreDropbacksAndUnchartedRushingKeepsItsPreviousPrice() {
        let team = Career(seed: 39057).clubs[0]
        let base = read(film(), in: team, handoffs: nil)
        let brisk = RushProduction(carries: 40, yards: 360, firstDowns: 17)
        let costly = RushProduction(carries: 40, yards: 46, firstDowns: 2)
        XCTAssertGreaterThan(read(film(scrambles: brisk), in: team, handoffs: nil).estimate, base.estimate)
        XCTAssertLessThan(read(film(scrambles: costly), in: team, handoffs: nil).estimate, base.estimate)
        var legacy = film()
        legacy.rushes = 140
        legacy.rushYards = 914
        legacy.rushUsage = nil
        let originalFilm = read(legacy, in: team, handoffs: nil)
        XCTAssertEqual(originalFilm.estimate, base.estimate)
        XCTAssertTrue(originalFilm.evidence.contains("Uncharted carries 140 for 914 yd"))
        var other = film()
        other.rushUsage?.runs[.kneel] = costly
        other.rushUsage?.runs[.sneak] = brisk
        XCTAssertEqual(read(other, in: team, handoffs: nil).estimate, base.estimate)
    }

    func testDesignedKeepsAreComparedWithTheAvailableBacksAndActualStaffCalls() {
        var team = Career(seed: 39057).clubs[0]
        team.plan.offense = .zone
        let weak = RushProduction(carries: 100, yards: 320, firstDowns: 17)
        let strong = RushProduction(carries: 100, yards: 570, firstDowns: 30)
        let keeps = RushProduction(carries: 100, yards: 560, firstDowns: 28)
        let base = read(film(), in: team, handoffs: weak).projectedGrade
        let local = read(film(keeps: keeps), in: team, handoffs: weak)
        XCTAssertGreaterThan(local.projectedGrade, base)
        XCTAssertGreaterThan(local.estimate, read(film(keeps: keeps), in: team, handoffs: strong).estimate)
        team.players.removeAll { $0.position == .edge }
        XCTAssertEqual(local.estimate, read(film(keeps: keeps), in: team, handoffs: weak).estimate)
        XCTAssertTrue(local.evidence.contains("Designed keeps 100 for 560 yd"))
        XCTAssertTrue(local.evidence.contains("3.2 yd/handoff"))
        team.plan.offense = .protected
        let inProtection = read(film(keeps: keeps), in: team, handoffs: weak).projectedGrade - read(film(), in: team, handoffs: weak).projectedGrade
        XCTAssertGreaterThan(inProtection, 0)
        XCTAssertLessThan(inProtection, local.projectedGrade - base)
        XCTAssertEqual(read(film(keeps: keeps), in: team, handoffs: nil).projectedGrade,
                       read(film(), in: team, handoffs: nil).projectedGrade)
    }

    func testExtraInefficientKeepsCannotEarnAPremiumAndShortConversionsStayUseful() {
        var team = Career(seed: 39057).clubs[0]
        team.plan.offense = .zone
        let handoff = RushProduction(carries: 100, yards: 440, firstDowns: 23)
        let base = read(film(), in: team, handoffs: handoff).estimate
        let low = RushProduction(carries: 30, yards: 78, firstDowns: 3)
        let many = RushProduction(carries: 90, yards: 234, firstDowns: 9)
        XCTAssertLessThan(read(film(keeps: low), in: team, handoffs: handoff).estimate, base)
        XCTAssertLessThanOrEqual(read(film(keeps: many), in: team, handoffs: handoff).estimate,
                                 read(film(keeps: low), in: team, handoffs: handoff).estimate)
        let conversions = RushProduction(carries: 30, yards: 78, firstDowns: 16, touchdowns: 5)
        XCTAssertEqual(read(film(keeps: conversions), in: team, handoffs: handoff).estimate, base)
    }
}
