import XCTest
@testable import PersonnelCore

final class RunCheckTests: XCTestCase {
    private func clubs() -> [GameClub] { Career(seed: 6412).clubs }

    /// The share of the quarterback's own draws that check to the run, and the checks themselves.
    private func checks(_ offense: GameClub, against defense: GameClub, nickel: Bool, heavy: Bool = true,
                        safetyDown: Bool = false) throws -> (share: Double, calls: [RunCheck]) {
        let group = Formation(attackers: try AvailableRoster(offense), defenders: try AvailableRoster(defense),
                              nickel: nickel, heavy: heavy, targetDraw: 0.5, leftEdge: false,
                              offensiveWear: [:], defensiveWear: [:])
        let calls = (0..<1_000).compactMap { RunCheck.call(group: group, safetyDown: safetyDown, staff: offense.plan,
                                                           draw: (Double($0) + 0.5) / 1_000) }
        return (Double(calls.count) / 1_000, calls)
    }

    private func passer(_ club: GameClub, awareness: Double) -> GameClub {
        var club = club
        for index in club.players.indices where club.players[index].position == .qb {
            club.players[index].skills.awareness = awareness
        }
        return club
    }

    func testAQuarterbackChecksToTheRunMostOftenAgainstALightBox() throws {
        let all = clubs()
        var lightShare = 0.0, fullShare = 0.0
        for index in 0..<8 {
            let offense = all[index], defense = all[index + 8]
            let light = try checks(offense, against: defense, nickel: true)
            let full = try checks(offense, against: defense, nickel: false)
            let rolled = try checks(offense, against: defense, nickel: true, safetyDown: true)
            // Six in the box against seven blockers is light; a third linebacker or a safety walked down is not.
            XCTAssertTrue(light.calls.allSatisfy { $0.box == 6 && !$0.misread })
            XCTAssertTrue(full.calls.allSatisfy { $0.box == 7 && $0.misread })
            XCTAssertTrue(rolled.calls.allSatisfy { $0.box == 7 && $0.misread })
            XCTAssertGreaterThan(light.share, full.share)
            lightShare += light.share
            fullShare += full.share
        }
        XCTAssertGreaterThan(lightShare, 0)
        XCTAssertGreaterThan(fullShare, 0, "a quarterback can misread a full box")
    }

    func testRecognitionFollowsTheQuarterbacksAwarenessAndTheStaffsLatitude() throws {
        let all = clubs()
        let sharp = passer(all[2], awareness: 90), raw = passer(all[2], awareness: 62)
        let sharpLight = try checks(sharp, against: all[11], nickel: true).share
        let rawLight = try checks(raw, against: all[11], nickel: true).share
        let sharpFull = try checks(sharp, against: all[11], nickel: false).share
        let rawFull = try checks(raw, against: all[11], nickel: false).share
        // The aware passer sees more light boxes and misreads fewer full ones.
        XCTAssertGreaterThan(sharpLight, rawLight)
        XCTAssertLessThan(sharpFull, rawFull)

        var loose = all[2], tight = all[2]
        loose.plan.adaptation = 1
        tight.plan.adaptation = 0
        XCTAssertGreaterThan(try checks(loose, against: all[11], nickel: true).share,
                             try checks(tight, against: all[11], nickel: true).share)
    }

    func testOnlyHeavierGroupsOnEarlyDownsCanCheck() throws {
        let all = clubs()
        XCTAssertEqual(try checks(all[3], against: all[12], nickel: true, heavy: false).share, 0)
        // A lead back is a seventh blocker too (#420), and 22 personnel has eight.
        let attackers = try AvailableRoster(all[3]), defenders = try AvailableRoster(all[12])
        func blockers(heavy: Bool, back: Bool, wing: Bool) -> Int? {
            RunCheck.blockers(in: Formation(attackers: attackers, defenders: defenders, nickel: false, heavy: heavy,
                                            targetDraw: 0.5, leftEdge: false, offensiveWear: [:], defensiveWear: [:],
                                            secondBack: back, wing: wing))
        }
        XCTAssertNil(blockers(heavy: false, back: false, wing: false))
        XCTAssertEqual(blockers(heavy: true, back: false, wing: false), 7)
        XCTAssertEqual(blockers(heavy: false, back: true, wing: false), 7)
        XCTAssertEqual(blockers(heavy: true, back: true, wing: true), 8)
        XCTAssertTrue(RunCheck.applies(quarter: 1, seconds: 600, margin: 0, down: 1, distance: 10))
        XCTAssertFalse(RunCheck.applies(quarter: 1, seconds: 600, margin: 0, down: 3, distance: 6))
        XCTAssertFalse(RunCheck.applies(quarter: 1, seconds: 600, margin: 0, down: 2, distance: 2))
        XCTAssertFalse(RunCheck.applies(quarter: 4, seconds: 90, margin: -3, down: 1, distance: 10))
        XCTAssertFalse(RunCheck.applies(quarter: 4, seconds: 600, margin: -14, down: 1, distance: 10))
    }

    func testCheckedRunsAreChartedHandoffsBehindTheEnds() throws {
        var league = Career(seed: 81_013)
        try league.acceptJob(league.openings[0])
        var checked = 0, misread = 0, traced = 0, light = 0
        var passer = Set<Int>()
        for fixture in league.schedule where fixture.week <= 18 {
            let home = league.weeklyPlan(for: fixture.home, against: fixture.away).team
            let away = league.weeklyPlan(for: fixture.away, against: fixture.home).team
            var match = try FootballGame(home: home, away: away, seed: UInt64(fixture.id) &* 7_919 &+ 31)
            for play in match.finish().events {
                guard let check = play.runCheck else { continue }
                checked += 1
                let personnel = try XCTUnwrap(play.personnel)
                XCTAssertTrue(personnel.twoReceivers)
                XCTAssertLessThanOrEqual(play.down, 2)
                XCTAssertNil(play.shortYardage)
                XCTAssertNil(play.readOption)
                XCTAssertNil(play.receiverMotion)
                XCTAssertNil(play.pass)
                XCTAssertTrue([.run, .fumble].contains(play.kind), play.detail)
                XCTAssertTrue(play.detail.contains("checked to the run"), play.detail)
                if check.misread { misread += 1 } else {
                    light += 1
                    // Seven blockers see a light box only against nickel; 13 and 22 bring eight (#420).
                    XCTAssertTrue(personnel.nickel || personnel.wingEnd == true)
                }
                // The playside end is on the field, and his man, when charted, is a defender on the field.
                let end = try XCTUnwrap(check.endID)
                XCTAssertTrue(play.offensiveUnit.suffix(3).contains(end))
                if let defender = check.defenderID {
                    traced += 1
                    XCTAssertTrue(play.defensiveUnit.contains(defender))
                    XCTAssertNotNil(check.sealed)
                }
                if let id = play.offensiveUnit.first { passer.insert(id) }
            }
        }
        XCTAssertGreaterThan(checked, 30)
        XCTAssertGreaterThan(light, misread)
        XCTAssertGreaterThan(traced, 0)
        XCTAssertGreaterThan(passer.count, 5)
    }

    func testAGamebookWithoutChecksStillLoads() throws {
        var play = PlayEvent(id: 1, quarter: 1, seconds: 600, offenseID: 0, down: 1, toGo: 10, spot: 30, kind: .run, yards: 4)
        play.runCheck = RunCheck(box: 6, misread: false)
        let data = try JSONEncoder().encode(play)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertNotNil(object["runCheck"])
        object["runCheck"] = nil
        let old = try JSONDecoder().decode(PlayEvent.self, from: JSONSerialization.data(withJSONObject: object))
        XCTAssertNil(old.runCheck)
    }
}
