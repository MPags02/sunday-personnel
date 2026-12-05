import XCTest
@testable import PersonnelCore

final class HandoffConceptTests: XCTestCase {
    func testTheCallerCanUseBothConceptsAndRespondToAvailableBlockersAndTheFront() throws {
        let clubs = Career(seed: 80711).clubs
        var team = clubs[3]
        let defense = try AvailableRoster(clubs[5])
        let movementGuard = try XCTUnwrap(team.depth(at: .og).first(where: { $0.weeksOut == 0 })?.id)
        let back = try XCTUnwrap(team.depth(at: .rb).first(where: { $0.weeksOut == 0 })?.id)
        func group() throws -> Formation {
            Formation(attackers: try AvailableRoster(team), defenders: defense, nickel: true, heavy: false,
                      targetDraw: 0.5, leftEdge: true, offensiveWear: [:], defensiveWear: [:])
        }
        func wides(_ g: Formation, _ plan: StaffPlan, _ front: ShortYardageFront? = nil) -> Int {
            (0..<1000).filter { HandoffConcept.call(for: plan, in: g, front: front, draw: (Double($0) + 0.5) / 1000) == .wideZone }.count
        }
        let opening = try group()
        var plan = team.plan
        plan.offense = .zone
        let zone = wides(opening, plan)
        plan.offense = .protected
        let downhill = wides(opening, plan)
        XCTAssertGreaterThan(zone, downhill)
        XCTAssertLessThan(zone, 1000)
        XCTAssertGreaterThan(downhill, 0)
        plan.offense = .zone
        let pinched = ShortYardageFront(yardsToGoal: 1, down: 3, distance: 1, group: opening, plan: defense.club.plan,
                                       recent: [], offenseID: team.id, draw: 0)
        let open = ShortYardageFront(yardsToGoal: 1, down: 3, distance: 1, group: opening, plan: defense.club.plan,
                                     recent: [], offenseID: team.id, draw: 0.99)
        XCTAssertGreaterThan(wides(opening, plan, pinched), wides(opening, plan, open))

        plan.offense = .quick
        let i = try XCTUnwrap(team.players.firstIndex { $0.id == movementGuard })
        team.players[i].skills.speed = 40
        let slow = try group()
        team.players[i].skills.speed = 90
        let fast = try group()
        XCTAssertEqual(fast.offense[3].id, movementGuard)
        XCTAssertGreaterThan(wides(fast, plan), wides(slow, plan))
        let r = try XCTUnwrap(team.players.firstIndex { $0.id == back })
        team.players[r].style.patience = 0.05
        let direct = try group()
        team.players[r].style.patience = 0.95
        let patient = try group()
        XCTAssertEqual(patient.back.id, back)
        XCTAssertGreaterThan(wides(patient, plan), wides(direct, plan))
    }

    func testAPlayedHandoffKeepsItsRealBlockingCallAcrossFilmAndOldSaveDecoding() throws {
        var clubs = Career(seed: 95614).clubs
        clubs[0].plan.offense = .protected
        clubs[1].plan.offense = .zone
        var witnessed = Set<String>()
        for seed in 1...8 {
            var game = try FootballGame(home: clubs[0], away: clubs[1], seed: UInt64(seed))
            let record = game.finish()
            for dead in record.events where dead.kind == .offensivePenalty || dead.kind == .defensivePenalty || dead.sneak != nil {
                XCTAssertNil(dead.handoffConcept)
            }
            let real = record.events.filter { $0.runRead != nil && ($0.kind == .run || $0.kind == .fumble) }
            let runners = Set(real.compactMap(\.carrierID))
            for event in real {
                let concept = try XCTUnwrap(event.handoffConcept)
                let blocking = try XCTUnwrap(event.film(name: String.init).chart.first { $0.label == "Blocking" })
                XCTAssertTrue(blocking.value.hasPrefix(concept.rawValue))
                let chart = event.film(name: String.init).chart
                if concept.rawValue == event.attack?.rawValue {
                    XCTAssertFalse(chart.contains { $0.label == "Offensive scheme" || $0.label == "Offense" })
                    if let underCenter = event.personnel?.underCenter {
                        XCTAssertEqual(chart.first { $0.label == "Alignment" }?.value, underCenter ? "Under center" : "Shotgun")
                    }
                } else {
                    XCTAssertTrue(chart.contains { $0.label == "Offensive scheme" })
                }
                XCTAssertTrue(event.offensiveUnit.contains(try XCTUnwrap(event.carrierID)))
                witnessed.insert("\(event.offenseID) \(concept.rawValue)")
            }
            for id in runners {
                let wides = real.filter { $0.carrierID == id && $0.handoffConcept == .wideZone }.count
                XCTAssertEqual(record.players[id]?.film?.assignments?.wideZone ?? 0, wides)
            }
            let actual = try XCTUnwrap(real.first)
            let saved = try JSONDecoder().decode(PlayEvent.self, from: JSONEncoder().encode(actual))
            XCTAssertEqual(saved.handoffConcept, actual.handoffConcept)
            var legacy = actual
            legacy.handoffConcept = nil
            let older = try JSONDecoder().decode(PlayEvent.self, from: JSONEncoder().encode(legacy))
            XCTAssertNil(older.handoffConcept)
            XCTAssertEqual(older.film(name: String.init).chart.first { $0.label == "Blocking" }?.value, actual.runRead?.lane.label)
            XCTAssertEqual(older.firstRunContact, actual.firstRunContact)
            var oldBook = GameRecord(homeID: record.homeID, awayID: record.awayID)
            oldBook.append(older)
            let runner = try XCTUnwrap(older.carrierID)
            XCTAssertEqual(oldBook.players[runner]?.film?.assignments?.wideZone, older.attack == .zone ? 1 : 0)
        }
        XCTAssertEqual(witnessed.count, 4)
    }
}
