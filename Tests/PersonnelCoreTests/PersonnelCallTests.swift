import XCTest
@testable import PersonnelCore

final class PersonnelCallTests: XCTestCase {
    private func end(_ id: Int, catching: Double, blocking: Double) -> Athlete {
        Athlete(id: id, name: "End \(id)", position: .te, age: 26,
                skills: Skills(power: blocking, speed: catching, technique: blocking, awareness: 60, hands: catching, stamina: 70),
                style: Tendencies(vertical: 0.5, risk: 0.5, patience: 0.5))
    }

    func testTheCallLeansWithTheSecondTightEndsRoleAndKeepsTheSituationsPassRate() {
        let spread = StaffPlan(offense: .spread, defense: .quarters)
        let blocker = [end(1, catching: 70, blocking: 60), end(2, catching: 40, blocking: 85)]
        let catcher = [end(1, catching: 70, blocking: 60), end(3, catching: 85, blocking: 40)]
        for (rate, share) in [(0.58, 0.19), (0.70, 0.30), (0.42, 0.50)] {
            let heavy = spread.personnelPassRate(rate, heavy: true, heavyShare: share, ends: blocker)
            let light = spread.personnelPassRate(rate, heavy: false, heavyShare: share, ends: blocker)
            // Two tight ends throw less and three receivers more, and the situation's pass rate is unchanged.
            XCTAssertLessThan(heavy, rate)
            XCTAssertGreaterThan(light, rate)
            XCTAssertEqual(share * heavy + (1 - share) * light, rate, accuracy: 1e-9)
            // A second end who catches like a receiver gives the defense less of a run tell.
            let catching = spread.personnelPassRate(rate, heavy: true, heavyShare: share, ends: catcher)
            XCTAssertGreaterThan(catching, heavy)
            // A max-protection system keeps its ends in to protect anyway, so its personnel tells less.
            let protected = StaffPlan(offense: .protected, defense: .quarters)
            XCTAssertGreaterThan(protected.personnelPassRate(rate, heavy: true, heavyShare: share, ends: blocker), heavy)
        }
        // Without a second tight end, or when the coach never or always uses two, nothing changes.
        XCTAssertEqual(spread.personnelPassRate(0.6, heavy: true, heavyShare: 0.3, ends: Array(blocker.prefix(1))), 0.6)
        XCTAssertEqual(spread.personnelPassRate(0.6, heavy: false, heavyShare: 0, ends: blocker), 0.6)
    }

    func testTwoTightEndsThrowLessThanThreeReceiversOverAnOpeningSeason() throws {
        var league = Career(seed: 76_214)
        try league.acceptJob(league.openings[0])
        var heavy = (passes: 0, plays: 0), light = (passes: 0, plays: 0)
        for fixture in league.schedule where fixture.week <= 18 {
            let home = league.weeklyPlan(for: fixture.home, against: fixture.away).team
            let away = league.weeklyPlan(for: fixture.away, against: fixture.home).team
            var match = try FootballGame(home: home, away: away, seed: UInt64(fixture.id) &* 104_729 &+ 3)
            for play in match.finish().events where play.down == 1 && play.toGo == 10 && play.quarter <= 3 && (20...80).contains(play.spot) {
                guard let call = OffensiveCallFilm.charts(play), let personnel = play.personnel else { continue }
                if personnel.twoTightEnds { heavy.plays += 1; heavy.passes += call.pass ? 1 : 0 }
                else { light.plays += 1; light.passes += call.pass ? 1 : 0 }
            }
        }
        XCTAssertGreaterThan(heavy.plays, 2_000)
        XCTAssertLessThan(Double(heavy.passes) / Double(heavy.plays), Double(light.passes) / Double(light.plays))
    }
}
