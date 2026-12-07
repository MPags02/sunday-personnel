import XCTest
@testable import PersonnelCore

final class CarryThroughContactTests: XCTestCase {

    func testProBackEscapeKeepsNeutralRunnerAndDefenderAdvantage() {
        let defense = Skills(power: 70, speed: 70, technique: 70, awareness: 70, hands: 60, stamina: 75)
        let style = Tendencies(vertical: 0.5, risk: 0.5, patience: 0.5)
        for power in [45.0, 70.0, 95.0] {
            var runner = Athlete(id: 1, name: "Runner", position: .rb, age: 25, skills: defense, style: style)
            runner.skills.power = power
            let pro = LinebackerRunFit(handoffRunner: runner, defender: defense)
            let film = LinebackerRunFit(runnerAwareness: defense.awareness, runnerPower: power, defender: defense)
            var betterTackler = defense
            betterTackler.technique += 12
            let tougherFit = LinebackerRunFit(handoffRunner: runner, defender: betterTackler)
            for zone in [false, true] {
                let base = film.escapeChance(space: 0.5, zone: zone, tired: 0.1)
                let sensitivity = LinebackerRunFit.contactSensitivity(zone: zone)
                let adjusted = pro.escapeChance(space: 0.5, zone: zone, tired: 0.1)
                XCTAssertEqual(adjusted, base - (power - 70) * sensitivity / 2, accuracy: 1e-12)
                XCTAssertEqual(tougherFit.escapeChance(space: 0.5, zone: zone, tired: 0.1),
                               adjusted - 6 * sensitivity, accuracy: 1e-12)
                runner.position = .wr
                let receiver = LinebackerRunFit(handoffRunner: runner, defender: defense)
                XCTAssertEqual(receiver.escapeChance(space: 0.5, zone: zone, tired: 0.1), base)
            }
            XCTAssertEqual(pro.carryThroughContact(space: 0.5, stride: 0.6, angle: 0.7, tired: 0.1).gained,
                           film.carryThroughContact(space: 0.5, stride: 0.6, angle: 0.7, tired: 0.1).gained)
            XCTAssertEqual(pro.carryAfterContact(space: 0.5, stride: 0.6, angle: 0.7, tired: 0.1),
                           film.carryAfterContact(space: 0.5, stride: 0.6, angle: 0.7, tired: 0.1))
        }
    }
    func testSameLineAndContactSeparatePowerFromBlockingAndPreserveSquareFits() throws {
        let defense = Skills(power: 70, speed: 70, technique: 70, awareness: 70, hands: 60, stamina: 75)
        let strong = LinebackerRunFit(runnerAwareness: 75, runnerPower: 95, defender: defense)
        let light = LinebackerRunFit(runnerAwareness: 75, runnerPower: 45, defender: defense)
        XCTAssertEqual(strong.contactDepth(space: 0.4, stride: 0.6, timingGain: 0), light.contactDepth(space: 0.4, stride: 0.6, timingGain: 0))
        XCTAssertLessThan(strong.contactDepth(space: 0.2, stride: 0.6, timingGain: 0), strong.contactDepth(space: 0.8, stride: 0.6, timingGain: 0))
        let square = light.carryThroughContact(space: 0.2, stride: 0.2, angle: 0, tired: 0).gained
        let glancing = light.carryThroughContact(space: 0.5, stride: 0.7, angle: 0.8, tired: 0).gained
        XCTAssertEqual(square, 0)
        XCTAssertGreaterThan(glancing, 1)
        XCTAssertGreaterThan(strong.carryThroughContact(space: 0.5, stride: 0.7, angle: 0.8, tired: 0).gained, glancing)
    }

    func testChartedCarriesReconcileAndUnknownEarlierCarriesStayAbsent() throws {
        let clubs = Career(seed: 96709).clubs
        var simulation = try FootballGame(home: clubs[2], away: clubs[5], seed: 78005)
        let game = simulation.finish()
        let carries = game.events.filter { $0.runRead?.firstContact?.yardsFromLine != nil }
        XCTAssertGreaterThan(carries.count, 5)
        XCTAssertTrue(carries.contains { play in
            guard let contact = play.runRead?.firstContact, let before = contact.yardsFromLine else { return false }
            return !contact.escaped && (1...3).contains(play.yards - before)
        })
        for (id, plays) in Dictionary(grouping: carries, by: { $0.carrierID! }) {
            let line = try XCTUnwrap(game.players[id])
            let split = try XCTUnwrap(line.rushUsage?.contactYards)
            XCTAssertEqual(split.carries, plays.count)
            XCTAssertEqual(split.before, plays.reduce(0) { $0 + $1.runRead!.firstContact!.yardsFromLine! })
            XCTAssertEqual(split.before + split.after, plays.reduce(0) { $0 + $1.yards })
            let before = String(format: "%.1f", Double(split.before) / Double(plays.count))
            let after = String(format: "%.1f", Double(split.after) / Double(plays.count))
            XCTAssertTrue(line.rushUsageFacts.contains("Contact · \(before) yd before / \(after) after per carry (\(plays.count) charted)"))
        }
        let witnessed = try XCTUnwrap(carries.first)
        let contact = try XCTUnwrap(witnessed.runRead?.firstContact)
        XCTAssertTrue(witnessed.defensiveUnit.contains(contact.defenderID))
        let gain = witnessed.yards - (try XCTUnwrap(contact.yardsFromLine))
        XCTAssertTrue(witnessed.film(name: String.init).chart.contains { $0.label == "First contact" && $0.value.contains("\(gain) yd after") })

        var old = witnessed
        old.runRead?.firstContact?.yardsFromLine = nil
        let roundtrip = try JSONDecoder().decode(PlayEvent.self, from: JSONEncoder().encode(old))
        XCTAssertEqual(roundtrip.firstRunContact?.defenderID, contact.defenderID)
        XCTAssertFalse(roundtrip.film(name: String.init).chart.contains { $0.value.contains("yd after") })
        var olderGame = RushUsage()
        olderGame.recordCarry(.handoff, play: roundtrip)
        XCTAssertNil(try JSONDecoder().decode(RushUsage.self, from: JSONEncoder().encode(olderGame)).contactYards)
        let player = try XCTUnwrap(game.players[witnessed.carrierID!])
        let observed = try XCTUnwrap(player.rushUsage)
        olderGame.add(observed)
        XCTAssertEqual(olderGame.contactYards, observed.contactYards)
        XCTAssertGreaterThan(olderGame.runs[.handoff]?.carries ?? 0, observed.runs[.handoff]?.carries ?? 0)
    }

    func testContactShortOfGoalThatDoesNotStopTheTouchdownIsNoStop() throws {
        let clubs = Career(seed: 96709).clubs
        var simulation = try FootballGame(home: clubs[2], away: clubs[5], seed: 78005)
        let plays = simulation.finish().events
        var finish = try XCTUnwrap(plays.first { $0.kind == .run && $0.runRead?.firstContact?.yardsFromLine != nil })
        let defender = try XCTUnwrap(finish.firstRunContact?.defenderID)
        finish.runRead?.firstContact = RunRead.Contact(defenderID: defender, escaped: false, yardsFromLine: 0)
        finish.spot = 99
        finish.yards = 1
        finish.points = 6
        finish.scoringTeam = finish.offenseID
        var game = GameRecord(homeID: clubs[2].id, awayID: clubs[5].id)
        game.append(finish)
        XCTAssertEqual(game.players[defender]?.runContacts?.contacts, 1)
        XCTAssertEqual(game.players[defender]?.runContacts?.stops, 0)
        XCTAssertTrue(finish.film(name: String.init).chart.contains { $0.label == "First contact" && $0.value.contains("through contact for TD") })
    }
}
