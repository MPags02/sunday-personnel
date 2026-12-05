import XCTest
@testable import PersonnelCore

final class ShortYardageTests: XCTestCase {
    func testFieldSpaceAndPinchedGapsAreIndependent() throws {
        let clubs = Career(seed: 78340).clubs
        let off = clubs[7], def = clubs[19]
        let group = Formation(attackers: try AvailableRoster(off), defenders: try AvailableRoster(def), nickel: false,
                              heavy: true, targetDraw: 0.4, leftEdge: false, offensiveWear: [:], defensiveWear: [:])
        func front(goal: Bool, pinched: Bool, outside: Bool) -> ShortYardageFront {
            var front = ShortYardageFront(yardsToGoal: goal ? 1 : 40, down: 3, distance: 1, group: group, plan: def.plan,
                                          recent: [], offenseID: off.id, draw: pinched ? 0 : 1)
            front.assign(in: group, zone: false, option: nil, draw: outside ? 0 : 1)
            return front
        }
        let balanced = front(goal: false, pinched: false, outside: false)
        let pinch = front(goal: false, pinched: true, outside: false)
        let goal = front(goal: true, pinched: false, outside: false)
        XCTAssertLessThan(pinch.lane(in: group), balanced.lane(in: group))
        XCTAssertGreaterThan(pinch.contactDepthCost, balanced.contactDepthCost)
        XCTAssertLessThan(goal.lane(in: group), balanced.lane(in: group))
        XCTAssertGreaterThan(goal.contactDepthCost, balanced.contactDepthCost)
        XCTAssertFalse(goal.adjusted)
        let edge = front(goal: false, pinched: true, outside: true)
        XCTAssertGreaterThan(edge.lane(in: group), front(goal: false, pinched: false, outside: true).lane(in: group))
        XCTAssertEqual(edge.blockerID, group.tackle.id)
        XCTAssertEqual(edge.defenderID, group.edge.id)
        XCTAssertTrue(ShortYardageFront.applies(down: 2, distance: 1, spot: 98))
        XCTAssertFalse(ShortYardageFront.applies(down: 2, distance: 1, spot: 50))
        XCTAssertFalse(ShortYardageFront.applies(down: 4, distance: 3, spot: 85))

        var observed = PlayEvent(id: 0, quarter: 2, seconds: 300, offenseID: off.id, down: 3,
                                 toGo: 2, spot: 64, kind: .run, yards: 3)
        observed.shortYardage = balanced
        observed.firstDown = true
        var adaptive = def.plan, fixed = def.plan
        adaptive.defensiveAdaptation = 1
        fixed.defensiveAdaptation = 0
        let series = [observed, observed][...]
        let fixedFront = ShortYardageFront(yardsToGoal: 40, down: 3, distance: 2, group: group, plan: fixed, recent: series, offenseID: off.id, draw: 0.70)
        let changed = ShortYardageFront(yardsToGoal: 40, down: 3, distance: 2, group: group, plan: adaptive, recent: series, offenseID: off.id, draw: 0.70)
        XCTAssertFalse(fixedFront.pinched)
        XCTAssertTrue(changed.pinched && changed.adjusted)
    }

    func testFourthAndOneAndGoalToGoFavorAnInsideSqueeze() throws {
        let clubs = Career(seed: 78340).clubs
        let off = clubs[7], def = clubs[19]
        let group = Formation(attackers: try AvailableRoster(off), defenders: try AvailableRoster(def), nickel: false,
                              heavy: true, targetDraw: 0.4, leftEdge: false, offensiveWear: [:], defensiveWear: [:])
        func pinches(down: Int, distance: Int, goal: Int = 35) -> Int {
            (0..<1_000).filter { draw in
                ShortYardageFront(yardsToGoal: goal, down: down, distance: distance, group: group, plan: def.plan,
                                  recent: [], offenseID: off.id, draw: Double(draw) / 1_000).pinched
            }.count
        }
        XCTAssertGreaterThan(pinches(down: 4, distance: 1), pinches(down: 3, distance: 1))
        XCTAssertGreaterThan(pinches(down: 3, distance: 1), pinches(down: 3, distance: 2))
        XCTAssertEqual(pinches(down: 3, distance: 2), pinches(down: 4, distance: 2))
        XCTAssertGreaterThan(pinches(down: 1, distance: 3, goal: 3), pinches(down: 1, distance: 5, goal: 5))
        XCTAssertGreaterThan(pinches(down: 2, distance: 4, goal: 4), pinches(down: 2, distance: 5, goal: 5))
    }

    func testAWholeYardCarryCannotScoreBeforeTheBallReachesTheGoalLine() {
        XCTAssertEqual(FootballGame.roundedCarryYards(0.99, yardsToGoal: 1), 0)
        XCTAssertEqual(FootballGame.roundedCarryYards(1, yardsToGoal: 1), 1)
        XCTAssertEqual(FootballGame.roundedCarryYards(1.49, yardsToGoal: 1), 1)
        XCTAssertEqual(FootballGame.roundedCarryYards(3.9, yardsToGoal: 4), 3)
        XCTAssertEqual(FootballGame.roundedCarryYards(4, yardsToGoal: 4), 4)
        XCTAssertEqual(FootballGame.roundedCarryYards(0.75, yardsToGoal: 10), 1)
        XCTAssertEqual(FootballGame.roundedCarryYards(-0.75, yardsToGoal: 1), -1)
    }

    func testRunPathsMatchTheLiveAthletesAndAcceptedPenaltiesClearTheAssignment() throws {
        let clubs = Career(seed: 78340).clubs
        var offense = clubs[7]
        offense.plan.offense = .zone
        for index in offense.players.indices where offense.players[index].position == .qb { offense.players[index].skills.speed = 95 }
        var tracks: Set<ShortYardageFront.Track> = []
        var observedKeeper = false, observedGoal = false
        for seed in 78011...78170 {
            var simulation = try FootballGame(home: offense, away: clubs[19], seed: UInt64(seed))
            let game = simulation.finish()
            for e in game.events {
                if [.offensivePenalty,.defensivePenalty,.kneel].contains(e.kind) { XCTAssertNil(e.shortYardage) }
                guard let front = e.shortYardage else { continue }
                XCTAssertTrue(ShortYardageFront.applies(down: e.down, distance: e.toGo, spot: e.spot))
                guard let track = front.track else { continue }
                tracks.insert(track)
                observedGoal = observedGoal || front.goalLine
                XCTAssertTrue(e.kind == .run || e.kind == .fumble)
                XCTAssertTrue(e.offensiveUnit.contains(try XCTUnwrap(e.carrierID)))
                let film = e.film(name: String.init)
                XCTAssertTrue(film.chart.contains { $0.label == "Defensive front" })
                if e.readOption?.kept == true {
                    observedKeeper = true
                    XCTAssertEqual(track, .outside)
                    XCTAssertNil(front.blockerID)
                    XCTAssertNil(front.defenderID)
                } else {
                    XCTAssertTrue(e.offensiveUnit.contains(try XCTUnwrap(front.blockerID)))
                    XCTAssertTrue(e.defensiveUnit.contains(try XCTUnwrap(front.defenderID)))
                    if e.readOption != nil { XCTAssertEqual(track, .inside) }
                }
                if let contact = e.firstRunContact { XCTAssertTrue(e.defensiveUnit.contains(contact.defenderID)) }
            }
        }
        XCTAssertEqual(tracks, [.inside,.outside])
        XCTAssertTrue(observedKeeper && observedGoal)
    }

    func testFieldCompressionTapersAndOlderCarriesKeepTheirRecordedFacts() throws {
        let clubs = Career(seed: 78340).clubs
        let off = clubs[7], def = clubs[19]
        let group = Formation(attackers: try AvailableRoster(off), defenders: try AvailableRoster(def), nickel: false,
                              heavy: true, targetDraw: 0.4, leftEdge: false, offensiveWear: [:], defensiveWear: [:])
        let fronts = (1...10).map { yards -> ShortYardageFront in
            var front = ShortYardageFront(yardsToGoal: yards, down: 2, distance: yards, group: group, plan: def.plan,
                                          recent: [], offenseID: off.id, draw: 0.1)
            front.assign(in: group, zone: true, option: nil, draw: 1)
            return front
        }
        for (near, far) in zip(fronts, fronts.dropFirst()) {
            XCTAssertGreaterThan(near.contactDepthCost, far.contactDepthCost)
            XCTAssertGreaterThanOrEqual(near.alignmentWeight, far.alignmentWeight)
        }
        var carry = PlayEvent(id: 0, quarter: 2, seconds: 300, offenseID: off.id, down: 3,
                              toGo: 1, spot: 64, kind: .run, yards: 3)
        carry.carrierID = group.back.id
        let legacy = try JSONEncoder().encode(carry)
        XCTAssertNil((try JSONSerialization.jsonObject(with: legacy) as? [String: Any])?["shortYardage"])
        let reopened = try JSONDecoder().decode(PlayEvent.self, from: legacy)
        XCTAssertNil(reopened.shortYardage)
        XCTAssertEqual(reopened.carrierID, group.back.id)
        XCTAssertFalse(reopened.film(name: String.init).chart.contains { $0.label == "Defensive front" })
    }
}
