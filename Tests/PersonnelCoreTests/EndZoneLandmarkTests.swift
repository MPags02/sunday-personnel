import Foundation
import XCTest
@testable import PersonnelCore

final class EndZoneLandmarkTests: XCTestCase {
    func testPhysicalAirDepthUsesTheWholeEndZoneAndOfficialYardageEndsAtTheGoal() throws {
        let clubs = Career(seed: 64_513).clubs
        var outcomes = Set<PlayKind>(), caughtDepths = Set<Int>()
        var oldChecked = false, turnoverChecked = false
        for seed in 1...384 {
            var game = try FootballGame(home: clubs[seed % 32], away: clubs[(seed + 7) % 32],
                                        seed: UInt64(64_513_000 + seed))
            let book = game.finish()
            for (index, play) in book.events.enumerated() {
                guard let air = play.pass?.targetAirYards, play.targetID != nil else { continue }
                let goal = 100 - play.spot
                XCTAssertLessThan(air, goal + 10)
                guard air > goal else { continue }
                outcomes.insert(play.kind)
                let film = play.film(name: String.init)
                XCTAssertTrue(film.chart.contains { $0.label == "Target depth" && $0.value == "\(air) air yd · \(air - goal) yd into end zone" })
                if play.kind == .completion {
                    caughtDepths.insert(air - goal)
                    XCTAssertEqual(play.yards, goal)
                    XCTAssertGreaterThanOrEqual(play.points, 6)
                    XCTAssertNil(play.pass?.catchPursuit)
                    XCTAssertNil(play.tackle)
                    XCTAssertFalse(film.chart.contains { $0.label == "After catch" })
                    if !oldChecked {
                        var earlier = play
                        earlier.pass?.targetAirYards = goal
                        earlier.pass?.chartedEndZoneDepth = nil
                        let restored = try PropertyListDecoder().decode(PlayEvent.self, from: PropertyListEncoder().encode(earlier))
                        XCTAssertEqual(restored.pass?.targetAirYards, goal)
                        XCTAssertTrue(restored.film(name: String.init).chart.contains { $0.label == "Target depth" && $0.value == "At least \(goal) air yd" })
                        oldChecked = true
                    }
                } else if play.kind == .interception {
                    XCTAssertEqual(ReceivingPlay.interceptionSpot(from: play.spot, airYards: air), 100)
                    // A defender can bring an end-zone pick out; EndZoneInterceptionTests checks those returns.
                    // One who stays in the end zone gives his club a touchback.
                    let returned = [.tackled, .sideline, .touchdown].contains(play.interceptionRun?.finish)
                    XCTAssertEqual(play.returnYards != nil, returned)
                    if !returned, index + 1 < book.events.count {
                        let next = book.events[index + 1]
                        if next.quarter == play.quarter {
                            XCTAssertNotEqual(next.offenseID, play.offenseID)
                            XCTAssertEqual(next.spot, 20)
                            turnoverChecked = true
                        }
                    }
                } else {
                    XCTAssertEqual(play.kind, .incompletion)
                    XCTAssertEqual(play.yards, 0)
                }
            }
            let official = book.events.filter { $0.kind == .completion }.map(\.yards).reduce(0, +)
            XCTAssertEqual(official, book.players.values.map(\.passYards).reduce(0, +))
            XCTAssertEqual(official, book.players.values.map(\.receivingYards).reduce(0, +))
            if outcomes == [.completion, .incompletion, .interception], caughtDepths.count >= 4, oldChecked, turnoverChecked { break }
        }
        XCTAssertEqual(outcomes, [.completion, .incompletion, .interception])
        XCTAssertGreaterThanOrEqual(caughtDepths.count, 4)
        XCTAssertTrue(oldChecked && turnoverChecked)
    }

    func testTheQuarterbackThrowsToTheReceiverRatherThanTheScoringLine() {
        let plane = ThrowGeometry(depthBehindLine: 7, lateralDistance: 14, airYards: 5)
        let endZone = ThrowGeometry(depthBehindLine: 7, lateralDistance: 14, airYards: 14)
        XCTAssertEqual(endZone.length, hypot(21.0, 14.0), accuracy: 0.0001)
        XCTAssertGreaterThan(endZone.length, plane.length)
        XCTAssertLessThan(endZone.placementFactor(technique: 70), plane.placementFactor(technique: 70))
        for seed in UInt64(1)...64 {
            XCTAssertEqual(ReceivingPlay.inboundsTarget(4, goal: 5, seed: seed), 4)
            XCTAssertEqual(ReceivingPlay.inboundsTarget(14, goal: 5, seed: seed), 14)
            XCTAssertTrue((10...14).contains(ReceivingPlay.inboundsTarget(45, goal: 5, seed: seed)))
        }
    }
}
