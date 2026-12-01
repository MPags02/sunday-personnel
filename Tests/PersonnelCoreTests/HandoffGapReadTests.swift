import XCTest
@testable import PersonnelCore

final class HandoffGapReadTests: XCTestCase {
    func testActualClimbingShoulderAndLinebackerRecognitionChangeTheRace() throws {
        let clubs = Career(seed: 28501).clubs
        func trials(recognition: Double, climbSpeed: Double) throws -> (clear: Int, sealed: Int, escaped: Int) {
            var home = clubs[4], away = clubs[5]
            for index in home.players.indices where [.og, .c].contains(home.players[index].position) {
                home.players[index].skills.speed = climbSpeed
                home.players[index].skills.technique = climbSpeed
                home.players[index].skills.awareness = climbSpeed
            }
            for index in away.players.indices where away.players[index].position == .lb {
                away.players[index].skills.awareness = recognition
            }
            var clear = 0, sealed = 0, escaped = 0
            let offense = try AvailableRoster(home), defense = try AvailableRoster(away)
            for left in [false, true] {
                let group = Formation(attackers: offense, defenders: defense, nickel: true, heavy: false,
                    targetDraw: 0.3, leftEdge: left, offensiveWear: [:], defensiveWear: [:])
                for seed in 1...600 {
                    var draw = RandomSource(seed: UInt64(seed))
                    let zone = seed % 2 == 0
                    let read = RunRead(space: 0, zone: zone, back: group.back, draw: 0.4)
                    let approach = HandoffApproach(in: group, zone: zone, optionGive: false, underCenter: seed % 3 == 0,
                        tired: 0, random: &draw)
                    let combo = RunFrontContact.Combination(in: group, random: &draw)
                    let front = RunFrontContact(in: group, zone: zone, optionGive: false, approach: approach, read: read,
                        earlyRead: read, combination: combo, random: &draw)
                    let gap = HandoffGapRead(in: group, combination: combo, approach: approach, read: read, zone: zone,
                        safetyDown: false, front: front, random: &draw)
                    if front?.acrossAtExchange == true { XCTAssertNil(gap) }
                    guard let gap else { continue }
                    XCTAssertNotEqual(gap.chart.blockerID, combo.anchor.id)
                    XCTAssertEqual(gap.chart.blockerID, combo.climber.id)
                    XCTAssertTrue(group.defense.contains { $0.id == gap.chart.linebackerID && $0.position == .lb })
                    if gap.chart.blockerSealed {
                        sealed += 1
                        XCTAssertNil(gap.chart.contactTenths)
                    } else {
                        clear += 1
                        XCTAssertLessThan(gap.depth, -0.5)
                        let hit = try XCTUnwrap(gap.chart.contactTenths)
                        XCTAssertGreaterThanOrEqual(hit, gap.chart.exchangeTenths)
                        if let front {
                            let lead = (front.contactTime - Double(hit) / 10) * approach.upfield(pressed: read.pressed)
                            // The chart stores tenths. Rounding can move the recorded crossing by half a frame.
                            XCTAssertGreaterThanOrEqual(lead, 1 - 0.051 * approach.upfield(pressed: read.pressed))
                        }
                        let finish = gap.finish(runner: group.back, approach: approach, pressed: read.pressed, zone: zone,
                            tired: 0, wrap: draw.unit(), random: &draw)
                        if finish.escaped { escaped += 1 }
                    }
                }
            }
            return (clear, sealed, escaped)
        }
        let fast = try trials(recognition: 88, climbSpeed: 68)
        let slow = try trials(recognition: 50, climbSpeed: 68)
        let strongClimb = try trials(recognition: 88, climbSpeed: 90)
        XCTAssertGreaterThan(fast.clear, slow.clear)
        XCTAssertGreaterThan(fast.clear, strongClimb.clear)
        XCTAssertGreaterThan(strongClimb.sealed, fast.sealed)
        XCTAssertGreaterThan(fast.escaped, 0)
    }

    func testMissingHistoricalClimbStaysUncharted() throws {
        let player = try XCTUnwrap(Career(seed: 28501).clubs.first?.depth(at: .rb).first)
        let read = RunRead(space: 0, zone: true, back: player, draw: 0.5)
        let reopened = try JSONDecoder().decode(RunRead.self, from: JSONEncoder().encode(read))
        XCTAssertNil(reopened.climbingBlock)
        XCTAssertNil(reopened.firstContact)
    }
}
