import XCTest
@testable import PersonnelCore

final class TightEndRouteRoleTests: XCTestCase {
    private func even(_ value: Double) -> Skills {
        Skills(power: value, speed: value, technique: value, awareness: value, hands: value, stamina: value)
    }

    private func calls(receiving: Skills, blocking: Skills) throws -> (route: Int, inline: Int, other: Int,
                                                                         second: (route: Int, inline: Int)) {
        let teams = Career(seed: 64513).clubs
        let roster = try AvailableRoster(teams[0]), opponent = try AvailableRoster(teams[1])
        var unit = roster.offensiveUnit(twoEnds: true, wear: [:])
        XCTAssertEqual(unit[9].position, .te)
        XCTAssertEqual(unit[10].position, .te)
        // The blocking end lines up in the first end's alignment, which the base call reads more often.
        unit[9].skills = blocking
        unit[10].skills = receiving
        var result = (route: 0, inline: 0, other: 0, second: (route: 0, inline: 0))
        for trial in 0..<400 {
            var group = Formation(attackers: roster, defenders: opponent, nickel: false, heavy: true,
                                  targetDraw: (Double(trial) + 0.5) / 400, leftEdge: true,
                                  offensiveWear: [:], defensiveWear: [:], selectedOffense: unit)
            group.callFirstRoute(for: .zone)
            switch group.target.id {
            case unit[10].id: result.route += 1
            case unit[9].id: result.inline += 1
            default: result.other += 1
            }
            let slot = unit.firstIndex(where: { $0.id == group.target.id })!
            XCTAssertEqual(group.corner.id, group.defense[group.personnel.coverSlot(forReceiver: slot)].id)
            var draw = RandomSource(seed: UInt64(trial) &+ 9_104)
            let second = group.complementaryPattern(for: .zone, excluding: nil, draw: &draw)
            if second.slot == 10 { result.second.route += 1 }
            if second.slot == 9 { result.second.inline += 1 }
        }
        return result
    }

    func testABlockingEndBesideAReceivingEndRunsFewerRoutesThanAMatchedPair() throws {
        var receiver = even(70), blocker = even(70)
        receiver.hands = 84; receiver.speed = 80; receiver.power = 58; receiver.technique = 64
        blocker.hands = 58; blocker.speed = 60; blocker.power = 84; blocker.technique = 78
        let matched = try calls(receiving: even(70), blocking: even(70))
        let split = try calls(receiving: receiver, blocking: blocker)
        // A matched pair both run full routes: neither end's reads move to the outside receivers.
        XCTAssertGreaterThan(matched.inline, matched.route / 2)
        XCTAssertLessThan(split.inline * 2, matched.inline)
        XCTAssertLessThan(split.second.inline * 2, matched.second.inline)
        // The reads he gives up go to the routes still running, so the throws stay in the concept.
        XCTAssertGreaterThan(split.other, matched.other)
        XCTAssertEqual(split.route + split.inline + split.other, 400)
    }

    func testTheRoutesGoToTheEndWhoseReceivingStandsOutWhereverHeLinesUp() throws {
        var receiver = even(70), blocker = even(70)
        receiver.hands = 84; receiver.speed = 80
        blocker.power = 84; blocker.technique = 80
        let calls = try calls(receiving: receiver, blocking: blocker)
        XCTAssertGreaterThan(calls.route, calls.inline * 2)
    }
}
