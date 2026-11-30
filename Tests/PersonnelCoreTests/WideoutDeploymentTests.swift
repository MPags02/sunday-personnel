import XCTest
@testable import PersonnelCore

final class WideoutDeploymentTests: XCTestCase {
    func testMovingAReceiverReusesTheElevenSelectedFromTheDepthChart() throws {
        let teams = Career(seed: 64513).clubs
        var club = teams[0]
        let wideouts = club.depth(at: .wr)
        club.move(wideouts[2].id, to: 0)
        let offense = try AvailableRoster(club), defense = try AvailableRoster(teams[1])
        let selected = offense.offensiveUnit(twoEnds: false, wear: [:])
        var inside = Set<Int>()
        for n in UInt64(1)...256 {
            let aligned = offense.alignReceivers(selected, against: defense, seed: n)
            XCTAssertEqual(Set(aligned.map(\.id)), Set(selected.map(\.id)))
            XCTAssertEqual(aligned[9].id, selected[9].id)
            XCTAssertEqual(aligned[0...6].map(\.id), selected[0...6].map(\.id))
            XCTAssertEqual(aligned, offense.alignReceivers(selected, against: defense, seed: n))
            inside.insert(aligned[10].id)
        }
        XCTAssertEqual(inside, Set([selected[7].id, selected[8].id, selected[10].id]))
        XCTAssertEqual(selected[7].id, wideouts[2].id)
        let two = offense.offensiveUnit(twoEnds: true, wear: [:])
        XCTAssertEqual(two, offense.alignReceivers(two, against: defense, seed: 12))
    }

    func testTheInsideJobRespondsToReceiverFitAndCostsAnotherReceiverThatAlignment() throws {
        let team = Career(seed: 64514).clubs[0]
        let players = team.depth(at: .wr)
        var specialist = players[0], outside = players[0]
        specialist.skills.technique = 95
        specialist.skills.awareness = 94
        specialist.skills.speed = 67
        specialist.style.vertical = 0.18
        outside.skills.technique = 65
        outside.skills.awareness = 67
        outside.skills.speed = 97
        outside.style.vertical = 0.92
        let insideGroup = ReceiverDeployment(first: specialist, second: players[1], third: players[2], plan: team.plan)
        let speedGroup = ReceiverDeployment(first: outside, second: players[1], third: players[2], plan: team.plan)
        XCTAssertGreaterThan(insideGroup.slotShare(at: 0), speedGroup.slotShare(at: 0))
        XCTAssertLessThan(insideGroup.slotShare(at: 2), speedGroup.slotShare(at: 2))
        for group in [insideGroup, speedGroup] {
            XCTAssertEqual((0...2).map { group.slotShare(at: $0) }.reduce(0, +), 1, accuracy: 0.000001)
            var counts = [0, 0, 0]
            for i in 0..<1000 { counts[group.slotRank(draw: (Double(i) + 0.5) / 1000)] += 1 }
            for i in counts.indices { XCTAssertEqual(Double(counts[i]) / 1000, group.slotShare(at: i), accuracy: 0.002) }
        }
    }
}
