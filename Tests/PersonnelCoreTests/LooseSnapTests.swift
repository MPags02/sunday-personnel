import XCTest
@testable import PersonnelCore

/// #379, #395: a snap or handoff the offense fumbles on its own, before any contact.
final class LooseSnapTests: XCTestCase {
    private func games(seeds: [UInt64], count: Int) throws -> [GameRecord] {
        var all: [GameRecord] = []
        for seed in seeds {
            let clubs = Career(seed: seed).clubs
            for i in 0..<count {
                let home = i % clubs.count, away = (i * 7 + 3) % clubs.count
                guard home != away else { continue }
                var game = try FootballGame(home: clubs[home], away: clubs[away], seed: seed &* 10_007 &+ UInt64(i))
                all.append(game.finish())
            }
        }
        return all
    }

    private func isLooseSnap(_ play: PlayEvent) -> Bool {
        play.kind == .abortedSnap || play.detail.contains("at the mesh")
    }

    func testTheOffenseLosesSomeSnapsOnItsOwnMostlyByTheQuarterbackAndUsuallyFallsOnTheBall() throws {
        let sample = try games(seeds: [5, 17, 29], count: 120)
        var loose: [(PlayEvent, PlayEvent?)] = []
        for game in sample {
            for (index, play) in game.events.enumerated() where isLooseSnap(play) {
                loose.append((play, game.events.indices.contains(index + 1) ? game.events[index + 1] : nil))
            }
        }
        // NFL 2021-24: about 0.3 per team-game, 82% of the designed-run ones by the quarterback, a quarter lost.
        let perTeamGame = Double(loose.count) / Double(2 * sample.count)
        XCTAssertGreaterThan(perTeamGame, 0.1)
        XCTAssertLessThan(perTeamGame, 0.6)
        let aborted = loose.filter { $0.0.kind == .abortedSnap }
        XCTAssertGreaterThan(Double(aborted.count) / Double(loose.count), 0.6)
        XCTAssertLessThan(aborted.count, loose.count, "backs still lose some handoffs at the mesh")
        let lost = loose.filter { $0.0.contactFumble?.lost == true }
        XCTAssertGreaterThan(lost.count, 0)
        XCTAssertLessThan(Double(lost.count) / Double(loose.count), 0.45)
        for (play, next) in loose {
            let ball = try XCTUnwrap(play.contactFumble)
            XCTAssertNil(ball.forcedBy)
            XCTAssertEqual(ball.carrierID, play.carrierID)
            XCTAssertTrue((-4...0).contains(play.yards))
            XCTAssertNil(play.offensiveHolding)
            XCTAssertNil(play.tackle)
            XCTAssertNil(play.firstRunContact)
            if play.kind == .abortedSnap {
                XCTAssertEqual(play.rushingType, .abortedSnap)
                XCTAssertNil(play.runRead)
                XCTAssertNil(play.pass)
            } else {
                XCTAssertEqual(play.kind, .run)
                XCTAssertTrue(play.rushingType == .handoff || play.rushingType == .optionGive)
            }
            let recoverer = try XCTUnwrap(ball.recoveredBy)
            XCTAssertTrue((ball.lost ? play.defensiveUnit : play.offensiveUnit).contains(recoverer),
                          "the recoverer is on the field for the side that keeps the ball")
            if ball.lost, let next, next.kind != .kickoff, play.points == 0 {
                XCTAssertNotEqual(next.offenseID, play.offenseID, "a lost snap turns the ball over")
            }
        }
    }

    func testAbortedSnapsAreQuarterbackRushesThroughTheBoxScore() throws {
        var checked = 0
        for game in try games(seeds: [43], count: 160) {
            let aborted = game.events.filter { $0.kind == .abortedSnap }
            for id in Set(aborted.compactMap(\.carrierID)) {
                let plays = aborted.filter { $0.carrierID == id }
                let line = try XCTUnwrap(game.players[id])
                XCTAssertEqual(line.rushUsage?.runs[.abortedSnap]?.carries, plays.count)
                XCTAssertEqual(line.rushUsage?.runs[.abortedSnap]?.yards, plays.reduce(0) { $0 + $1.yards })
                XCTAssertEqual(line.rushUsage?.runs.values.reduce(0) { $0 + $1.carries }, line.rushes)
                XCTAssertGreaterThanOrEqual(line.contactFumbles?.fumbles ?? 0, plays.count)
                XCTAssertGreaterThanOrEqual(line.contactFumbles?.lost ?? 0, plays.filter { $0.contactFumble?.lost == true }.count)
                XCTAssertTrue(plays.allSatisfy { $0.film(name: { String($0) }).result.hasPrefix("Aborted snap") })
                checked += plays.count
            }
        }
        XCTAssertGreaterThan(checked, 0)
    }
}
