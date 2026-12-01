import XCTest
@testable import PersonnelCore

final class ReceiverMotionTests: XCTestCase {
    private func group(seed: UInt64 = 3012, heavy: Bool = false) throws -> Formation {
        let teams = Career(seed: seed).clubs
        return Formation(attackers: try AvailableRoster(teams[4]), defenders: try AvailableRoster(teams[10]),
            nickel: true, heavy: heavy, targetDraw: 0.2, leftEdge: true, offensiveWear: [:], defensiveWear: [:])
    }

    func testCallerSelectsOnlyAvailableReceiversAndARealDestinationBlocker() throws {
        let three = try group(), heavy = try group(heavy: true)
        var eager = StaffPlan(offense: .zone, defense: .quarters), sparse = eager
        eager.receiverMotionPreference = 0.95
        sparse.receiverMotionPreference = 0.05
        var many = 0, few = 0, runners = Set<Int>()
        for seed in UInt64(0)..<9_000 {
            var a = RandomSource(seed: seed), b = a, c = a
            if let motion = JetSweep.call(in: three, plan: eager, down: 2, toGo: 8, wear: [:], random: &a) {
                if motion.handoff { many += 1; runners.insert(motion.receiver.id) }
                XCTAssertEqual(motion.receiver.position, .wr)
                XCTAssertTrue(three.offense.contains { $0.id == motion.receiver.id })
                XCTAssertNotEqual(motion.receiver.id, motion.lead.id)
                XCTAssertNotEqual(motion.edge.id, motion.force.id)
            }
            if JetSweep.call(in: three, plan: sparse, down: 2, toGo: 8, wear: [:], random: &b)?.handoff == true {
                few += 1
            }
            if let motion = JetSweep.call(in: heavy, plan: eager, down: 2, toGo: 8, wear: [:], random: &c) {
                XCTAssertEqual(motion.receiver.id, heavy.offense[7].id)
                XCTAssertNotEqual(motion.receiver.id, heavy.offense[10].id)
            }
        }
        XCTAssertGreaterThan(many, few * 3)
        XCTAssertEqual(runners.count, 2)
    }

    func testTheOutsideBlockAndTheForcePlayerChangeNetYards() throws {
        let formation = try group()
        var draw = RandomSource(seed: 44)
        let plan = StaffPlan(offense: .zone, defense: .quarters)
        let motion = try XCTUnwrap((0..<2_000).lazy.compactMap { _ in
            JetSweep.call(in: formation, plan: plan, down: 1, toGo: 10, wear: [:], random: &draw)
        }.first(where: \.handoff))
        func sweep(blocker: Double, force: Double) -> JetSweep {
            var lead = motion.lead, contain = motion.force
            lead.skills.technique = blocker; lead.skills.power = blocker
            contain.skills.technique = force; contain.skills.power = force
            return JetSweep(receiver: motion.receiver, lead: lead, force: contain, edge: motion.edge,
                            tackle: motion.tackle, support: motion.support, backside: motion.backside,
                            handoff: true, follows: motion.follows, left: motion.left)
        }
        let won = sweep(blocker: 95,force: 45), lost = sweep(blocker: 45,force: 95)
        var heldBlocks = 0, lostBlocks = 0, goodYards = 0, badYards = 0
        for seed in UInt64(0)..<1_000 {
            var a = RandomSource(seed: seed), b = a
            let good = won.carry(underCenter: true, safetyDown: false, shell: .quarters, yardsToGoal: 75, random: &a)
            let bad = lost.carry(underCenter: true, safetyDown: false, shell: .quarters, yardsToGoal: 75, random: &b)
            heldBlocks += good.chart.sealed == true ? 1 : 0
            lostBlocks += bad.chart.sealed == true ? 1 : 0
            goodYards += good.yards
            badYards += bad.yards
            XCTAssertEqual(good.chart.blockerID, won.lead.id)
            XCTAssertEqual(good.chart.forceID, won.force.id)
            if let id = good.chart.finisherID { XCTAssertTrue(formation.defense.contains { $0.id == id }) }
        }
        XCTAssertGreaterThan(heldBlocks, lostBlocks)
        XCTAssertGreaterThan(goodYards, badYards)
    }
}
