import XCTest
@testable import PersonnelCore

final class FrontRotationTests: XCTestCase {
    private func tackles(_ reserveSkills: Skills? = nil) throws -> (AvailableRoster, [Int]) {
        var team = Career(seed: 64516).clubs[4]
        let depth = team.depth(at: .dt)
        let ids = Array(depth.prefix(3).map(\.id))
        for i in team.players.indices where team.players[i].position == .dt {
            team.players[i].skills = depth[0].skills
            team.players[i].weeksOut = ids.contains(team.players[i].id) ? 0 : 2
            if team.players[i].id == ids[2], let reserveSkills { team.players[i].skills = reserveSkills }
        }
        return (try AvailableRoster(team), ids)
    }

    func testCloseReserveRelievesAStarterOverHisSnapPlan() throws {
        let (roster, ids) = try tackles()
        XCTAssertEqual(roster.rotatedFront(wear: [:], load: [:])[1]?.id, ids[0])
        XCTAssertEqual(roster.rotatedFront(wear: [:], load: [:])[2]?.id, ids[1])
        let heavy = [ids[0]: 0.92, ids[1]: 0.58]
        let front = roster.rotatedFront(wear: [:], load: heavy)
        XCTAssertEqual(front[1]?.id, ids[2])
        XCTAssertEqual(front[2]?.id, ids[1])
        // A starter who is still fresher than the reserve keeps the snap.
        XCTAssertEqual(roster.rotatedFront(wear: [ids[2]: 0.4], load: heavy)[1]?.id, ids[0])
    }

    func testFarWeakerReserveOnlySpellsAWornStarter() throws {
        let weak = Skills(power: 35, speed: 35, technique: 35, awareness: 35, hands: 35, stamina: 35)
        let (roster, ids) = try tackles(weak)
        XCTAssertEqual(roster.rotatedFront(wear: [:], load: [ids[0]: 0.92])[1]?.id, ids[0])
        XCTAssertEqual(roster.rotatedFront(wear: [ids[0]: 1.05], load: [ids[0]: 0.92])[1]?.id, ids[2])
    }

    func testPlanGrowsWithTheDropOffToTheReserve() throws {
        let (roster, ids) = try tackles()
        let starter = try XCTUnwrap(roster.byPosition[.dt]?.first { $0.id == ids[0] })
        var weaker = starter
        weaker.skills = Skills(power: 40, speed: 40, technique: 40, awareness: 40, hands: 40, stamina: 40)
        XCTAssertGreaterThan(FrontSnapPlan.share(starter: starter, relief: weaker), FrontSnapPlan.share(starter: starter, relief: starter))
    }

    /// The GM's depth chart sets the line rotation: a reserve rated above the GM's chosen starter
    /// does not take over his snaps, though a worn starter is still spelled (#423).
    func testGMsChosenStarterKeepsHisSnapPlanOverABetterReserve() throws {
        var team = Career(seed: 64516).clubs[4]
        let depth = team.depth(at: .dt)
        let ids = Array(depth.prefix(3).map(\.id))
        let base = depth[0].skills
        for i in team.players.indices where team.players[i].position == .dt {
            team.players[i].skills = base
            team.players[i].weeksOut = ids.contains(team.players[i].id) ? 0 : 2
            if team.players[i].id == ids[0] {
                team.players[i].skills = Skills(power: 45, speed: 45, technique: 45, awareness: 45, hands: 45,
                                                stamina: base.stamina)
            }
        }
        let load = [ids[0]: 0.52]
        let rival = try AvailableRoster(team)
        XCTAssertEqual(rival.rotatedFront(wear: [:], load: load)[1]?.id, ids[2])
        team.plan.gmLineup = true
        let gm = try AvailableRoster(team)
        XCTAssertEqual(gm.rotatedFront(wear: [:], load: load)[1]?.id, ids[0])
        XCTAssertEqual(gm.rotatedFront(wear: [ids[0]: 1.1], load: load)[1]?.id, ids[2])
        let starter = try XCTUnwrap(gm.byPosition[.dt]?.first { $0.id == ids[0] })
        let reserve = try XCTUnwrap(gm.byPosition[.dt]?.first { $0.id == ids[2] })
        XCTAssertEqual(FrontSnapPlan.share(starter: starter, relief: reserve, depthOrder: true),
                       FrontSnapPlan.share(starter: starter, relief: starter, depthOrder: true))
    }

    /// On passing downs the GM's sub package takes his next end on the depth chart, and only in place of a
    /// tackle; a rival brings his best rested rusher, even for a starting end (#423).
    func testGMsPassRushPackageFollowsHisDepthOrder() throws {
        let league = Career(seed: 76_214)
        let attack = try AvailableRoster(league.clubs[0]).offensiveUnit(twoEnds: false, wear: [:])
        for index in league.clubs.indices {
            var club = league.clubs[index]
            let ends = club.depth(at: .edge).map(\.id)
            guard ends.count >= 4 else { continue }
            for i in club.players.indices where club.players[i].position == .edge {
                let id = club.players[i].id
                let rating: Double = id == ends[3] ? 98 : (id == ends[2] ? 40 : 55)
                club.players[i].skills = Skills(power: rating, speed: rating, technique: rating, awareness: rating,
                                                hands: 50, stamina: 90)
            }
            func front(gm: Bool) throws -> [Athlete] {
                club.plan.gmLineup = gm ? true : nil
                let roster = try AvailableRoster(club)
                var defense = roster.defensiveUnit(personnel: .init(twoTightEnds: false, nickel: true),
                                                   against: attack, wear: [:])
                _ = roster.alignFront(&defense, against: attack, wear: [:], passingFront: true, subPackage: true)
                return Array(defense[0...3])
            }
            XCTAssertTrue(try front(gm: false).contains { $0.id == ends[3] })
            let gmFront = try front(gm: true).map(\.id)
            XCTAssertFalse(gmFront.contains(ends[3]))
            XCTAssertTrue(gmFront.contains(ends[0]) && gmFront.contains(ends[1]))
            return
        }
        XCTFail("no club with four ends")
    }

    func testSlotCornersBlitzOnlyFromANickelFrontAndFrontsRotate() throws {
        let career = Career(seed: 64511)
        var slotBlitzes = 0, frontPlayers = Set<Int>(), reserveSnaps = 0
        for fixture in career.schedule.prefix(16) {
            let home = career.weeklyPlan(for: fixture.home, against: fixture.away)
            let away = career.weeklyPlan(for: fixture.away, against: fixture.home)
            var match = try FootballGame(home: home.team, away: away.team, seed: UInt64(fixture.home * 97 + fixture.away))
            let game = match.finish()
            for event in game.events where event.defensiveUnit.count == 11 && event.personnel != nil {
                let club = event.offenseID == game.homeID ? away.team : home.team
                let starters = Set([Position.edge, .dt].flatMap { position in
                    club.players.filter { $0.position == position && $0.weeksOut == 0 }.prefix(2).map(\.id) })
                for id in event.defensiveUnit[0...3] {
                    frontPlayers.insert(id)
                    if !starters.contains(id) { reserveSnaps += 1 }
                }
                guard let blitz = event.pass?.blitz, blitz.rusherID == event.defensiveUnit[6],
                      club.players.first(where: { $0.id == blitz.rusherID })?.position == .cb else { continue }
                slotBlitzes += 1
                XCTAssertEqual(event.personnel?.nickel, true)
                XCTAssertEqual(blitz.lane, .edge)
            }
        }
        XCTAssertGreaterThan(slotBlitzes, 0)
        XCTAssertGreaterThan(reserveSnaps, 0)
    }
}
