import XCTest
@testable import PersonnelCore

final class RunFrontContactTests: XCTestCase {
    func testReadingTheBlockOnlyChangesRecoveryOutsideTheTacklesReach() {
        func travel(_ offset: Double, _ recognition: Double, _ read: Double, _ step: Double = 0.5) -> Double {
            RunFrontContact.falseStepTravel(trackOffset: offset, recognition: recognition,
                                            blockerTechnique: 75, read: read, step: step)
        }
        XCTAssertEqual(travel(0.4, 45, 0.95), 0)
        XCTAssertEqual(travel(-2, 45, 0.60), travel(2, 45, 0.60))
        XCTAssertGreaterThan(travel(2, 45, 0.60), travel(2, 95, 0.60))
        XCTAssertEqual(travel(2, 45, 0.10), travel(2, 95, 0.10))
        XCTAssertEqual(travel(2, 45, 0.97), travel(2, 95, 0.97))
        XCTAssertGreaterThan(travel(2, 45, 0.97), travel(0.75, 45, 0.97))
        XCTAssertLessThan(travel(3, 45, 0.97, 0.2), travel(3, 45, 0.97, 0.8))
        XCTAssertEqual(travel(0.4, 45, 0.97, 0.8), 0)
    }

    func testOnlyTheAssignedInteriorDefendersRecognitionCanChangeHisArrival() throws {
        let clubs = Career(seed: 68411).clubs
        let offense = try AvailableRoster(clubs[4])
        func formation(_ defense: GameClub, left: Bool) throws -> Formation {
            Formation(attackers: offense, defenders: try AvailableRoster(defense), nickel: false, heavy: false,
                      targetDraw: 0.3, leftEdge: left, offensiveWear: [:], defensiveWear: [:])
        }
        let initial = try formation(clubs[2], left: true)
        let id = initial.defense[2].id
        let index = try XCTUnwrap(clubs[2].players.firstIndex { $0.id == id })
        var low = clubs[2], high = clubs[2]
        low.players[index].skills.awareness = 45
        high.players[index].skills.awareness = 95
        for left in [false, true] {
            let a = try formation(low, left: left), b = try formation(high, left: left)
            XCTAssertEqual(a.defense.map(\.id), b.defense.map(\.id))
            var changes = 0
            for seed in 1...500 {
                func contact(_ group: Formation) -> RunFrontContact? {
                    var random = RandomSource(seed: UInt64(seed))
                    return RunFrontContact(in: group, zone: true, optionGive: true, underCenter: false,
                        read: RunRead(space: 0, zone: true, back: group.back, draw: 0.5), tired: 0, random: &random)
                }
                let lhs = contact(a), rhs = contact(b)
                if let lhs, let rhs {
                    XCTAssertEqual(lhs.defender.id, rhs.defender.id)
                    XCTAssertEqual(lhs.blocker.id, rhs.blocker.id)
                    XCTAssertEqual(lhs.exchangeTime, rhs.exchangeTime)
                }
                if lhs?.contactTime != rhs?.contactTime || lhs?.depth != rhs?.depth {
                    XCTAssertTrue(left)
                    XCTAssertEqual(rhs?.defender.id, id)
                    changes += 1
                }
            }
            if left { XCTAssertGreaterThan(changes, 16) } else { XCTAssertEqual(changes, 0) }
        }
    }

    func testBothSidesUseTheirActualBlockAndAnOptionGiveLeavesTheReadEndAlone() throws {
        let clubs = Career(seed: 68411).clubs
        let offense = try AvailableRoster(clubs[4]), defense = try AvailableRoster(clubs[2])
        var missedTheBack = false
        for left in [false, true] {
            let group = Formation(attackers: offense, defenders: defense, nickel: true, heavy: false,
                                  targetDraw: 0.3, leftEdge: left, offensiveWear: [:], defensiveWear: [:])
            let read = RunRead(space: 0, zone: true, back: group.back, draw: 0.5)
            for give in [false, true] {
                var blockers = Set<Int>()
                for seed in 1...200 {
                    var draw = RandomSource(seed: UInt64(seed))
                    guard let entry = RunFrontContact(in: group, zone: true, optionGive: give, underCenter: nil,
                                                      read: read, tired: 0, random: &draw) else {
                        missedTheBack = true
                        continue
                    }
                    blockers.insert(entry.blocker.id)
                    XCTAssertLessThan(entry.exchangeTime, entry.contactTime)
                    XCTAssertLessThanOrEqual(entry.depth, 0.5)
                    if entry.defender.id == group.edge.id {
                        XCTAssertFalse(give)
                        XCTAssertEqual(entry.blocker.id, group.tackle.id)
                    } else {
                        XCTAssertEqual(entry.defender.id, group.defense[left ? 2 : 1].id)
                        XCTAssertTrue([group.offense[4].id, group.offense[left ? 3 : 5].id].contains(entry.blocker.id))
                    }
                }
                XCTAssertTrue(blockers.contains(group.offense[4].id))
                XCTAssertTrue(blockers.contains(group.offense[left ? 3 : 5].id))
                XCTAssertEqual(blockers.contains(group.tackle.id), !give)
            }
        }
        XCTAssertTrue(missedTheBack, "A defender still holding his block cannot claim first contact.")
    }

    func testSameRepsSeparateTheGuardsBlockFromTheBackFinishingContact() throws {
        let clubs = Career(seed: 80711).clubs
        var club = clubs[3]
        let id = try XCTUnwrap(club.depth(at: .og).first { $0.weeksOut == 0 }?.id)
        let defense = try AvailableRoster(clubs[5])
        func contacts(grade: Double) throws -> (hits: Int, totalDepth: Double) {
            let index = try XCTUnwrap(club.players.firstIndex { $0.id == id })
            club.players[index].skills.power = grade
            club.players[index].skills.technique = grade
            let group = Formation(attackers: try AvailableRoster(club), defenders: defense, nickel: false,
                                  heavy: true, targetDraw: 0.3, leftEdge: true, offensiveWear: [:], defensiveWear: [:])
            var hits = 0, strongerFinishes = 0, depth = 0.0
            for seed in 1...300 {
                var draw = RandomSource(seed: UInt64(seed))
                let read = RunRead(space: 0, zone: false, back: group.back, draw: 0.5)
                guard let front = RunFrontContact(in: group, zone: false, optionGive: true, underCenter: false,
                                                  read: read, tired: 0, random: &draw), front.blocker.id == id else { continue }
                hits += 1
                depth += front.depth
                var powerful = group.back, lighter = group.back
                powerful.skills.power = 90
                lighter.skills.power = 50
                var sameDraw = draw
                let strong = front.finish(back: powerful, tired: 0, wrap: 0.75, random: &draw)
                let light = front.finish(back: lighter, tired: 0, wrap: 0.75, random: &sameDraw)
                XCTAssertGreaterThanOrEqual(strong.yards, light.yards)
                if strong.yards > light.yards { strongerFinishes += 1 }
                XCTAssertEqual(strong.escaped, light.escaped)
                XCTAssertGreaterThanOrEqual(light.yards, front.depth)
            }
            XCTAssertGreaterThan(strongerFinishes, hits / 2)
            return (hits, depth)
        }
        let reserve = try contacts(grade: 50), starter = try contacts(grade: 90)
        XCTAssertGreaterThan(reserve.hits, starter.hits)
        XCTAssertGreaterThan(starter.hits, 0)
        XCTAssertGreaterThan(starter.totalDepth / Double(starter.hits), reserve.totalDepth / Double(reserve.hits))
    }

    func testRusherWhoClearsTheBlockMustTurnWhenTheRunnerCrossesHisFace() {
        let square = RunFrontContact.turnAtExchange(downhill: 4, lateralDistance: 0.6)
        let across = RunFrontContact.turnAtExchange(downhill: 4, lateralDistance: 3.8)
        let mirrored = RunFrontContact.turnAtExchange(downhill: 4, lateralDistance: -3.8)
        XCTAssertGreaterThan(across.angle, square.angle)
        XCTAssertLessThan(across.downhill, square.downhill)
        XCTAssertGreaterThan(across.downhill, 0)
        XCTAssertEqual(mirrored.downhill, across.downhill)
    }

    func testRecordedBlockReopensAndAnOlderContactKeepsItsOriginalFilm() throws {
        let clubs = Career(seed: 68411).clubs
        var game = try FootballGame(home: clubs[4], away: clubs[2], seed: 14)
        let plays = game.finish().events.filter { $0.firstRunContact?.block != nil }
        XCTAssertTrue(plays.contains { $0.shortYardage != nil })
        for play in plays {
            let contact = try XCTUnwrap(play.firstRunContact)
            let block = try XCTUnwrap(contact.block)
            XCTAssertTrue(play.defensiveUnit.contains(contact.defenderID))
            XCTAssertTrue(play.offensiveUnit.contains(block.blockerID))
            if let front = play.shortYardage {
                XCTAssertTrue((5...9).contains(front.yardsToGoal))
                XCTAssertLessThan(front.alignmentWeight, 1)
                XCTAssertNil(play.readOption)
                XCTAssertEqual(play.runRead?.lane, .penetration)
                XCTAssertEqual(play.runRead?.fitTrack, front.track == .outside ? .outside : .inside)
                XCTAssertEqual(contact.defenderID, front.defenderID)
                XCTAssertEqual(block.blockerID, front.blockerID)
                XCTAssertFalse(contact.escaped)
            }
            if play.tackleEligible && !contact.escaped {
                XCTAssertEqual(play.tackle?.playerID, contact.defenderID)
            } else if play.tackleEligible && play.points == 0 && play.ranOutOfBounds != true && play.contactFumble == nil {
                // A runner who broke the first contact was finished by another defender (#373).
                XCTAssertNotEqual(play.tackle?.playerID, contact.defenderID)
            } else if !play.tackleEligible {
                XCTAssertNil(play.tackle)
            }
            XCTAssertGreaterThan(block.contactTenths, block.exchangeTenths)
            XCTAssertEqual(play.runRead?.decision.contains("Front across at handoff"), block.beatenAtExchange)
            XCTAssertEqual(try JSONDecoder().decode(PlayEvent.self, from: JSONEncoder().encode(play)), play)
            XCTAssertTrue(play.film(name: String.init).chart.contains { $0.label == "First contact" && $0.value.contains("vs \(block.blockerID) ") })
        }
        var previous = try XCTUnwrap(plays.first { $0.shortYardage == nil })
        previous.runRead?.firstContact?.block = nil
        let legacy = try JSONDecoder().decode(PlayEvent.self, from: JSONEncoder().encode(previous))
        XCTAssertNil(legacy.firstRunContact?.block)
        XCTAssertEqual(legacy.firstRunContact, previous.firstRunContact)
        XCTAssertFalse(legacy.film(name: String.init).chart.contains { $0.label == "First contact" && $0.value.contains(" vs ") })
    }
}
