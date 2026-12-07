import XCTest
@testable import PersonnelCore

final class ShortYardageCallTests: XCTestCase {
    func testShortDistanceCallsUsePersonnelClockAndOffensiveStaff() throws {
        let career = Career(seed: 78450)
        let attack = try AvailableRoster(career.clubs[7]), defense = try AvailableRoster(career.clubs[19])
        func group(heavy: Bool) -> Formation {
            Formation(attackers: attack, defenders: defense, nickel: true, heavy: heavy, targetDraw: 0.2,
                      leftEdge: true, offensiveWear: [:], defensiveWear: [:])
        }
        let heavy = group(heavy: true), wide = group(heavy: false)
        let front = ShortYardageFront(yardsToGoal: 35, down: 3, distance: 2, group: heavy,
                                      plan: defense.club.plan, recent: [], offenseID: attack.club.id, draw: 0.5)
        var staff = attack.club.plan
        staff.sneakPreference = 0.5
        func call(_ group: Formation, _ down: Int, _ distance: Int, at spot: Int = 65,
                  using plan: StaffPlan, draw: Double = 0.5) -> ShortYardageCall? {
            ShortYardageCall(group: group, staff: plan, front: front, down: down, distance: distance, spot: spot, draw: draw)
        }
        let heavyOne = try XCTUnwrap(call(heavy, 3, 1, using: staff))
        let wideTwo = try XCTUnwrap(call(wide, 3, 2, using: staff))
        XCTAssertTrue(heavyOne.underCenter)
        XCTAssertFalse(wideTwo.underCenter)
        XCTAssertGreaterThan(wideTwo.passRate, heavyOne.passRate)
        XCTAssertNil(call(heavy, 3, 1, at: 99, using: staff))
        XCTAssertNil(call(heavy, 2, 1, using: staff))
        XCTAssertNil(call(heavy, 3, 3, using: staff))
        var willing = staff, protective = staff
        willing.sneakPreference = 0.90
        protective.sneakPreference = 0.10
        let draws = stride(from: 0.0, to: 1.0, by: 0.01)
        let choice = { (plan: StaffPlan) in draws.filter { call(wide, 4, 1, using: plan, draw: $0)?.underCenter == true }.count }
        XCTAssertGreaterThan(choice(willing), choice(protective))
        XCTAssertGreaterThan(ShortYardageCall.sneakClearance(down: 4, leverage: 4, pinched: false),
                             ShortYardageCall.sneakClearance(down: 3, leverage: -3, pinched: true))
        func clock(_ timeouts: Int, _ range: Bool) -> Double {
            staff.passCallRate(quarter: 4, seconds: 44, margin: -2, down: 3, distance: 1,
                               trailingTimeouts: timeouts, shortCall: heavyOne, withinKickRange: range)
        }
        XCTAssertGreaterThan(clock(0, false), clock(2, false))
        XCTAssertGreaterThan(clock(2, false), clock(2, true))
        let urgent = ShortYardageCall.hurry(quarter: 4, seconds: 23, margin: -5, timeouts: 0, withinKickRange: false)
        let canKick = ShortYardageCall.hurry(quarter: 4, seconds: 23, margin: -2, timeouts: 2, withinKickRange: true)
        XCTAssertGreaterThan(urgent, canKick)
        XCTAssertEqual(ShortYardageCall.hurry(quarter: 2, seconds: 23, margin: -5, timeouts: 0, withinKickRange: false), 0)
        XCTAssertFalse(try XCTUnwrap(ShortYardageCall(group: heavy, staff: staff, front: front, down: 3,
                        distance: 1, spot: 65, hurry: urgent, draw: 0.5)).underCenter)
    }

    func testLiveSavedEvidenceAndActualShortYardageActionShareTheSnap() throws {
        let career = Career(seed: 78450)
        var seen = Set<String>()
        for seed in 1...85 {
            var game = try FootballGame(home: career.clubs[7], away: career.clubs[19], seed: UInt64(seed))
            for p in game.finish().events {
                guard let under = p.personnel?.underCenter else { continue }
                if p.receiverMotion?.handoff == true {
                    XCTAssertEqual(p.carrierID, p.receiverMotion?.receiverID)
                    XCTAssertNil(p.runRead)
                } else {
                    XCTAssertTrue((3...4).contains(p.down) && (1...2).contains(p.toGo) && p.spot < 99)
                }
                XCTAssertNil(p.spike)
                if p.sneak != nil { XCTAssertTrue(under); XCTAssertEqual(p.toGo, 1); seen.insert("sneak") }
                if p.pass != nil { seen.insert(under ? "under-center pass" : "shotgun pass") }
                if p.runRead != nil && !under { seen.insert("shotgun handoff") }
                // A snap the quarterback never secured (#395) ends before any scheme or alignment shows.
                if p.kind == .abortedSnap { continue }
                let call = p.runRead == nil ? nil : p.handoffConcept
                let facts = p.film(name: String.init).chart.filter { ["Offense", "Offensive scheme", "Alignment"].contains($0.label) }
                XCTAssertEqual(facts.count, 1)
                let fact = try XCTUnwrap(facts.first)
                if let call {
                    XCTAssertEqual(fact.label, call.rawValue == p.attack?.rawValue ? "Alignment" : "Offensive scheme")
                } else {
                    XCTAssertEqual(fact.label, "Offense")
                }
                XCTAssertTrue(fact.value.lowercased().hasSuffix(under ? "under center" : "shotgun"))
                let saved = try JSONDecoder().decode(PlayEvent.self, from: JSONEncoder().encode(p))
                XCTAssertEqual(saved.personnel?.underCenter, under)
            }
        }
        XCTAssertEqual(seen, ["sneak", "under-center pass", "shotgun pass", "shotgun handoff"])
        let old = Data(#"{"twoTightEnds":true,"nickel":false}"#.utf8)
        XCTAssertNil(try JSONDecoder().decode(ScrimmagePersonnel.self, from: old).underCenter)
    }
}
