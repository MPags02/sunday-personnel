import XCTest
@testable import PersonnelCore

final class FrontFatigueTests: XCTestCase {
    func testATiredFrontRushesAndPursuesWorseWhileTheSameMenStayOnTheField() throws {
        let clubs = Career(seed: 80711).clubs
        let offense = try AvailableRoster(clubs[3])
        let defense = try AvailableRoster(clubs[5])
        func group(_ wear: [Int: Double]) -> Formation {
            Formation(attackers: offense, defenders: defense, nickel: false, heavy: false,
                      targetDraw: 0.5, leftEdge: true, offensiveWear: [:], defensiveWear: wear)
        }
        let fresh = group([:])
        let front = fresh.defense.filter { FrontFatigue.applies(to: $0.position) }
        XCTAssertFalse(front.isEmpty)
        // Below the rotation point the starters keep the snap, and wear under onset costs nothing.
        let early = group(Dictionary(uniqueKeysWithValues: front.map { ($0.id, FrontFatigue.onset) }))
        XCTAssertEqual(early.defense, fresh.defense)
        // The reserves are as worn as the starters, so the front rotation (#18) has no fresher man to send in.
        let line = (defense.byPosition[.edge] ?? []) + (defense.byPosition[.dt] ?? [])
        let late = group(Dictionary(uniqueKeysWithValues: line.map { ($0.id, 0.8) }))
        XCTAssertEqual(late.defense.map(\.id), fresh.defense.map(\.id))
        XCTAssertLessThan(late.rush, fresh.rush)
        XCTAssertLessThan(late.pursuit, fresh.pursuit)
        XCTAssertEqual(late.protection, fresh.protection)
        for (tired, rested) in zip(late.defense, fresh.defense) {
            XCTAssertEqual(tired.skills.awareness, rested.skills.awareness)
            XCTAssertEqual(tired.skills.stamina, rested.skills.stamina)
            if FrontFatigue.applies(to: rested.position) {
                XCTAssertLessThan(tired.skills.power, rested.skills.power)
                XCTAssertLessThan(tired.skills.speed, rested.skills.speed)
                XCTAssertLessThan(tired.skills.technique, rested.skills.technique)
                XCTAssertLessThan(rested.skills.power - tired.skills.power, 10)
            } else {
                XCTAssertEqual(tired, rested)
            }
        }
    }

    func testOnlyTheFrontWears() {
        let skills = Skills(power: 70, speed: 70, technique: 70, awareness: 70, hands: 70, stamina: 70)
        let style = Tendencies(vertical: 0.5, risk: 0.5, patience: 0.5)
        let backer = Athlete(id: 1, name: "Backer", position: .lb, age: 26, skills: skills, style: style)
        XCTAssertEqual(FrontFatigue.worn(backer, wear: 1.2), backer)
        let tackle = Athlete(id: 2, name: "Tackle", position: .dt, age: 26, skills: skills, style: style)
        XCTAssertEqual(FrontFatigue.worn(tackle, wear: 0.85).skills.power, 70 - 0.55 * FrontFatigue.physicalLoss, accuracy: 1e-9)
    }

    func testAnExactReadSeesATiredLinemanAsTired() throws {
        let clubs = Career(seed: 80711).clubs
        var reader = clubs[3]
        reader.plan.opponentRead = Dictionary(uniqueKeysWithValues: clubs[5].players.map { ($0.id, $0.skills) })
        let defense = try AvailableRoster(clubs[5])
        let fresh = Formation(attackers: try AvailableRoster(reader), defenders: defense, nickel: false, heavy: false,
                              targetDraw: 0.5, leftEdge: true, offensiveWear: [:], defensiveWear: [:])
        let wear = Dictionary(uniqueKeysWithValues: fresh.defense.map { ($0.id, 0.8) })
        let late = Formation(attackers: try AvailableRoster(reader), defenders: defense, nickel: false, heavy: false,
                             targetDraw: 0.5, leftEdge: true, offensiveWear: [:], defensiveWear: wear)
        for player in late.defense { XCTAssertEqual(late.offenseRead(player), player.skills) }
        XCTAssertLessThan(late.offenseRead(late.edge).power, fresh.offenseRead(fresh.edge).power)
    }
}
