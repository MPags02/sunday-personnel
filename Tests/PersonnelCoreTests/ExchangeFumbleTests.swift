import XCTest
@testable import PersonnelCore

/// #379: a handoff the offense fumbles on its own at the mesh, before any contact.
final class ExchangeFumbleTests: XCTestCase {
    private func exchanges(seeds: [UInt64], games: Int) throws -> (events: [[PlayEvent]], runs: Int, dropbacks: Int) {
        var all: [[PlayEvent]] = [], runs = 0, dropbacks = 0
        for seed in seeds {
            let clubs = Career(seed: seed).clubs
            for i in 0..<games {
                let home = i % clubs.count, away = (i * 7 + 3) % clubs.count
                guard home != away else { continue }
                var game = try FootballGame(home: clubs[home], away: clubs[away], seed: seed &* 10_007 &+ UInt64(i))
                let events = game.finish().events
                runs += events.filter { $0.kind == .run }.count
                dropbacks += events.filter { [.completion, .incompletion, .interception, .sack, .scramble].contains($0.kind) }.count
                all.append(events)
            }
        }
        return (all, runs, dropbacks)
    }

    func testTheOffenseFumblesSomeExchangesOnItsOwnAndUsuallyFallsOnTheBall() throws {
        let sample = try exchanges(seeds: [5, 17, 29], games: 120)
        var fumbles: [(PlayEvent, PlayEvent?)] = []
        for events in sample.events {
            for (index, event) in events.enumerated() where event.detail.contains("at the mesh") {
                fumbles.append((event, events.indices.contains(index + 1) ? events[index + 1] : nil))
            }
        }
        // NFL 2021-24: about 0.9% of designed runs, a quarter of them lost.
        let rate = Double(fumbles.count) / Double(sample.runs)
        XCTAssertGreaterThan(rate, 0.002)
        XCTAssertLessThan(rate, 0.012)
        let lost = fumbles.filter { $0.0.contactFumble?.lost == true }
        XCTAssertGreaterThan(lost.count, 0)
        XCTAssertLessThan(Double(lost.count) / Double(fumbles.count), 0.45)
        for (event, next) in fumbles {
            let loose = try XCTUnwrap(event.contactFumble)
            XCTAssertEqual(event.kind, .run)
            XCTAssertNil(loose.forcedBy)
            XCTAssertEqual(loose.carrierID, event.carrierID)
            XCTAssertTrue((-4...0).contains(event.yards))
            XCTAssertNil(event.offensiveHolding)
            XCTAssertNil(event.tackle)
            XCTAssertNil(event.firstRunContact)
            XCTAssertTrue(event.rushingType == .handoff || event.rushingType == .optionGive)
            let recoverer = try XCTUnwrap(loose.recoveredBy)
            let unit = loose.lost ? event.defensiveUnit : event.offensiveUnit
            XCTAssertTrue(unit.contains(recoverer), "the recoverer is on the field for the side that keeps the ball")
            if loose.lost, let next, next.kind != .kickoff, event.points == 0 {
                XCTAssertNotEqual(next.offenseID, event.offenseID, "a lost exchange turns the ball over")
            }
        }
    }

    func testExchangeFumblesReconcileThroughTheBoxScore() throws {
        let sample = try exchanges(seeds: [43], games: 160)
        var checked = 0
        for events in sample.events where events.contains(where: { $0.detail.contains("at the mesh") }) {
            var game = GameRecord(homeID: events[0].offenseID, awayID: -1)
            for event in events { game.append(event) }
            for event in events where event.detail.contains("at the mesh") {
                let loose = try XCTUnwrap(event.contactFumble)
                let carrier = try XCTUnwrap(game.players[loose.carrierID])
                XCTAssertGreaterThanOrEqual(carrier.contactFumbles?.fumbles ?? 0, 1)
                if loose.lost { XCTAssertGreaterThanOrEqual(carrier.contactFumbles?.lost ?? 0, 1) }
                checked += 1
            }
        }
        XCTAssertGreaterThan(checked, 0)
    }
}
