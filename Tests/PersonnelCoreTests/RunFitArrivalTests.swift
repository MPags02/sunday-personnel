import XCTest
@testable import PersonnelCore

final class RunFitArrivalTests: XCTestCase {
    func testLandmarkFrontScrapeAndBoxSafetySelectOnlyAvailableFitters() throws {
        let clubs = Career(seed: 68411).clubs
        var defense = clubs[2]
        let offense = try AvailableRoster(clubs[4])
        for i in defense.players.indices {
            defense.players[i].skills.speed = 70
            defense.players[i].skills.awareness = 70
        }
        let defenseRoster = try AvailableRoster(defense)
        func group(left: Bool, nickel: Bool) -> Formation {
            Formation(attackers: offense, defenders: defenseRoster, nickel: nickel, heavy: true,
                      targetDraw: 0.3, leftEdge: left, offensiveWear: [:], defensiveWear: [:])
        }
        func winners(_ group: Formation, _ track: RunFitArrival.Track,
                     safetyDown: Bool = false, scraping: Int? = nil) -> Set<Int> {
            var random = RandomSource(seed: 712)
            return Set((0..<160).map { _ in
                RunFitArrival(in: group, track: track, space: 0.7, safetyDown: safetyDown, scraping: scraping, draw: &random).defender.id
            })
        }
        let left = group(left: true, nickel: true), right = group(left: false, nickel: true)
        XCTAssertEqual(winners(left, .outside), [left.defense[5].id])
        XCTAssertEqual(winners(right, .outside), [right.defense[4].id])
        XCTAssertEqual(winners(right, .cutback), [right.defense[5].id])
        XCTAssertTrue(winners(right, .inside).contains(right.defense[4].id))
        XCTAssertEqual(winners(right, .outside, scraping: right.defense[4].id), [right.defense[5].id])
        XCTAssertTrue(winners(left, .outside, safetyDown: true).contains(left.defense[9].id))
        XCTAssertFalse(winners(left, .outside, safetyDown: true).contains(left.defense[10].id))
        let base = group(left: false, nickel: false)
        XCTAssertEqual(winners(base, .outside), [base.defense[6].id])
        let press = RunRead(space: 0.45, zone: true, back: base.back, draw: 0)
        XCTAssertEqual(RunFitArrival.runnerTrack(in: base, zone: true, read: press, front: nil, optionGive: false, draw: 0), .cutback)
        XCTAssertEqual(RunFitArrival.runnerTrack(in: base, zone: true, read: press, front: nil, optionGive: true, draw: 0), .inside)
        var front = ShortYardageFront(yardsToGoal: 2, down: 3, distance: 2, group: base, plan: defense.plan,
                                      recent: [], offenseID: offense.club.id, draw: 0)
        front.assign(in: base, zone: true, option: nil, draw: 0)
        XCTAssertEqual(RunFitArrival.runnerTrack(in: base, zone: true, read: press, front: front, optionGive: false, draw: 0), .outside)
    }

    func testRecordedContactAndRoleSurviveReloadAndOlderFilmKeepsItsOriginalTackler() throws {
        let clubs = Career(seed: 99171).clubs
        var game = try FootballGame(home: clubs[2], away: clubs[4], seed: 488)
        let result = game.finish()
        let plays = result.events.filter { $0.runRead?.fitTrack != nil }
        XCTAssertGreaterThan(plays.count, 3)
        for play in plays {
            let track = try XCTUnwrap(play.runRead?.fitTrack)
            let fitter = try XCTUnwrap(play.firstRunContact?.defenderID)
            XCTAssertTrue(play.defensiveUnit.contains(fitter))
            XCTAssertNotEqual(play.readOption?.scrapeID, fitter)
            XCTAssertTrue(play.film(name: String.init).chart.contains { $0.label == "Runner's read" && $0.value.contains(track.rawValue) })
            XCTAssertEqual(try JSONDecoder().decode(PlayEvent.self, from: JSONEncoder().encode(play)).runRead, play.runRead)
        }
        var legacy = try XCTUnwrap(plays.first)
        legacy.runRead?.fitTrack = nil
        let restored = try JSONDecoder().decode(PlayEvent.self, from: JSONEncoder().encode(legacy))
        XCTAssertEqual(restored.firstRunContact, legacy.firstRunContact)
        XCTAssertNil(restored.runRead?.fitTrack)
        XCTAssertTrue(restored.film(name: String.init).chart.contains { $0.label == "Runner's read" && $0.value == restored.runRead?.decision })
    }

    func testAQuickerReadChangesWhichActualLinebackerReachesTheSameLandmark() throws {
        let clubs = Career(seed: 68411).clubs
        let offense = try AvailableRoster(clubs[4])
        let id = try XCTUnwrap(clubs[2].depth(at: .lb).first { $0.weeksOut == 0 }?.id)
        func contacts(awareness: Double) throws -> Int {
            var defense = clubs[2]
            for i in defense.players.indices {
                defense.players[i].skills.awareness = defense.players[i].id == id ? awareness : 70
                defense.players[i].skills.speed = 70
            }
            let group = Formation(attackers: offense, defenders: try AvailableRoster(defense), nickel: false,
                                  heavy: false, targetDraw: 0.4, leftEdge: false, offensiveWear: [:], defensiveWear: [:])
            XCTAssertEqual(group.defense[4].id, id)
            var draw = RandomSource(seed: 1771), n = 0
            for _ in 0..<200 {
                let arrival = RunFitArrival(in: group, track: .inside, space: 0.6, safetyDown: false, scraping: nil, draw: &draw)
                if arrival.defender.id == id { n += 1 }
            }
            return n
        }
        XCTAssertGreaterThan(try contacts(awareness: 95), try contacts(awareness: 45))
    }
}
