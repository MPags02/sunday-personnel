import XCTest
@testable import PersonnelCore

final class FrontStuntTests: XCTestCase {
    private func duels(guardAwareness: Double, tackleAwareness: Double) throws -> (Formation, GameClub) {
        let league = Career(seed: 76_214)
        var offense = league.clubs[0]
        let defense = league.clubs[1]
        let first = Formation(attackers: try AvailableRoster(offense), defenders: try AvailableRoster(defense),
                              nickel: false, heavy: false, targetDraw: 0.65, leftEdge: true, offensiveWear: [:], defensiveWear: [:])
        for (id, awareness) in [(first.offense[3].id, guardAwareness), (first.offense[2].id, tackleAwareness)] {
            let index = offense.players.firstIndex { $0.id == id }!
            offense.players[index].skills.awareness = awareness
        }
        let group = Formation(attackers: try AvailableRoster(offense), defenders: try AvailableRoster(defense),
                              nickel: false, heavy: false, targetDraw: 0.65, leftEdge: true, offensiveWear: [:], defensiveWear: [:])
        return (group, defense)
    }

    /// The end and tackle trade lanes, each meets the other lane's blocker, and the faster man loops.
    func testATwistHandsEachRusherTheOtherLanesBlocker() throws {
        let (group, defense) = try duels(guardAwareness: 70, tackleAwareness: 70)
        let inside = group.interiorMatchup(overCenter: false), outside = group.edgeMatchup
        var calls = 0, pickups = 0
        for seed in UInt64(1)...4_000 {
            var draw = RandomSource(seed: seed)
            guard let stunt = FrontStunt.call(inside: inside, outside: outside, read: { $0.skills }, plan: defense.plan,
                                              passingDown: true, draw: &draw) else { continue }
            calls += 1
            pickups += stunt.chart.pickedUp ? 1 : 0
            XCTAssertEqual(stunt.inside.rusher.id, outside.rusher.id)
            XCTAssertEqual(stunt.inside.blocker.id, inside.blocker.id)
            XCTAssertEqual(stunt.outside.rusher.id, inside.rusher.id)
            XCTAssertEqual(stunt.outside.blocker.id, outside.blocker.id)
            let endLoops = outside.rusher.skills.speed >= inside.rusher.skills.speed
            XCTAssertEqual(stunt.chart.looperID, endLoops ? outside.rusher.id : inside.rusher.id)
            XCTAssertEqual(stunt.chart.kind, endLoops ? .tackleEnd : .endTackle)
            // A missed exchange leaves the looper's blocker turned the wrong way.
            if endLoops {
                XCTAssertEqual(stunt.inside.protection, inside.protection - (stunt.chart.pickedUp ? 0 : 35), accuracy: 1e-9)
                XCTAssertEqual(stunt.inside.rush, outside.rusher.skills.interiorRush - (stunt.chart.pickedUp ? 4 : 0), accuracy: 1e-9)
            }
        }
        XCTAssertGreaterThan(calls, 200)
        XCTAssertGreaterThan(pickups, 0)
        XCTAssertLessThan(pickups, calls)
    }

    /// Blockers who pass rushers off well pick up more twists, and a staff that reads them as slow calls more of them.
    func testAwareBlockersPickUpMoreAndReadSlowBlockersDrawMore() throws {
        func sample(_ awareness: Double, read readAwareness: Double?) throws -> (calls: Int, pickups: Int) {
            let (group, defense) = try duels(guardAwareness: awareness, tackleAwareness: awareness)
            let inside = group.interiorMatchup(overCenter: false), outside = group.edgeMatchup
            var calls = 0, pickups = 0
            for seed in UInt64(1)...6_000 {
                var draw = RandomSource(seed: seed)
                let read: (Athlete) -> Skills = { player in
                    var skills = player.skills
                    if let readAwareness { skills.awareness = readAwareness }
                    return skills
                }
                guard let stunt = FrontStunt.call(inside: inside, outside: outside, read: read, plan: defense.plan,
                                                  passingDown: false, draw: &draw) else { continue }
                calls += 1
                pickups += stunt.chart.pickedUp ? 1 : 0
            }
            return (calls, pickups)
        }
        let aware = try sample(92, read: 70), slow = try sample(45, read: 70)
        XCTAssertGreaterThan(Double(aware.pickups) / Double(aware.calls), Double(slow.pickups) / Double(slow.calls) + 0.2)
        // The call follows the staff's read, not the blockers' true awareness.
        XCTAssertEqual(aware.calls, slow.calls)
        XCTAssertGreaterThan(try sample(70, read: 50).calls, try sample(70, read: 90).calls)
    }

    func testLiveTwistsAgreeWithTheChartedRushers() throws {
        let league = Career(seed: 41_827)
        var seen = 0
        for fixture in league.schedule.prefix(16) {
            var match = try FootballGame(home: league.clubs[fixture.home], away: league.clubs[fixture.away],
                                         seed: 9_000 &+ UInt64(fixture.id))
            for play in match.finish().events {
                // The twist is run by the near front; a far edge or second tackle who got home first (#20, #430) is not part of it.
                guard let pass = play.pass, let stunt = pass.stunt, let lane = pass.rushLane, pass.blitz?.arrivedFirst != true,
                      pass.farEdgeLed != true, pass.secondInteriorLed != true
                else { continue }
                seen += 1
                // The looper and crasher are the two charted front rushers, in their new lanes.
                let interior = lane == .interior ? play.rusherID : pass.otherRush?.rusherID
                let edge = lane == .edge ? play.rusherID : pass.otherRush?.rusherID
                XCTAssertEqual(Set([interior, edge].compactMap { $0 }), Set([stunt.looperID, stunt.crasherID]))
                let film = play.film(name: { String($0) }).chart
                XCTAssertTrue(film.contains { $0.label == "Stunt" && $0.value.contains(String(stunt.looperID)) })
            }
        }
        XCTAssertGreaterThan(seen, 20)
    }

    func testOlderPassEvidenceWithoutAStuntStillDecodes() throws {
        var pass = PassEvidence(lookedDeep: false, target: nil, routeTime: 2.4, pressureTime: 1.6, actionTime: 1.6,
                                separated: false, pressured: false, result: .thrownAway, yards: 0)
        let plain = try JSONEncoder().encode(pass)
        XCTAssertNil(try JSONDecoder().decode(PassEvidence.self, from: plain).stunt)
        pass.stunt = StuntChart(kind: .tackleEnd, looperID: 4, crasherID: 5, pickedUp: false)
        XCTAssertEqual(try JSONDecoder().decode(PassEvidence.self, from: try JSONEncoder().encode(pass)).stunt, pass.stunt)
    }
}
