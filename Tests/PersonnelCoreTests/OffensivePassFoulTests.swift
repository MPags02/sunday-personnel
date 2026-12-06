import Foundation
import XCTest
@testable import PersonnelCore

final class OffensivePassFoulTests: XCTestCase {
    func testOffensiveInterferenceNeedsAReachableMarkerBeyondOneYard() {
        let clubs = Career(seed: 59_212).clubs
        let receiver = clubs[0].players.first { $0.position == .wr }!
        let corner = clubs[1].players.first { $0.position == .cb }!
        let close = (UInt64(1)...400).compactMap {
            OffensivePassFoul.pushOff(receiver: receiver, marker: corner, distanceAtBreak: 0.9, air: 12, seed: $0)
        }
        XCTAssertFalse(close.isEmpty)
        XCTAssertTrue(close.allSatisfy { $0.offenderID == receiver.id && $0.opponentID == corner.id && $0.depth == 12 })
        for seed in UInt64(1)...400 {
            XCTAssertNil(OffensivePassFoul.pushOff(receiver: receiver, marker: corner, distanceAtBreak: 1.8, air: 12, seed: seed))
            XCTAssertNil(OffensivePassFoul.pushOff(receiver: receiver, marker: corner, distanceAtBreak: 0.9, air: 1, seed: seed))
        }
    }

    func testLinemanIsJudgedAtTheThrowAndMarksThePreviousSpot() throws {
        let lineman = Career(seed: 59_212).clubs[0].players.first { $0.position == .ot }!
        let release = OffensivePassFoul.ReleasingLineman(player: lineman, startsAt: 1, stride: 2)
        XCTAssertNil(release.downfield(at: 1.75))
        let flag = try XCTUnwrap(release.downfield(at: 2.25))
        XCTAssertEqual(flag.offenderID, lineman.id)
        XCTAssertEqual(flag.depth, 1.75)
        XCTAssertEqual(flag.enforcedYards(from: 22), -5)
        XCTAssertEqual(flag.enforcedYards(from: 6), -3)
    }

    func testGroundingNeedsNoOutletAndEnforcesTheActualThrowSpotOrSafety() throws {
        let clubs = Career(seed: 59_212).clubs
        let quarterback = clubs[0].players.first { $0.position == .qb }!
        let edge = clubs[1].players.first { $0.position == .edge }!
        let flags = (UInt64(1)...400).compactMap {
            OffensivePassFoul.rushedDiscard(qb: quarterback, rusher: edge, depth: 12.5, hasOutlet: false, seed: $0)
        }
        let flag = try XCTUnwrap(flags.first)
        XCTAssertEqual(flag.enforcedYards(from: 39), -12)
        XCTAssertEqual(flag.enforcedYards(from: 14), -12)
        XCTAssertEqual(flag.enforcedYards(from: 12), -12)
        XCTAssertEqual(OffensivePassFoul(kind: .grounding, offenderID: quarterback.id, depth: -6).enforcedYards(from: 33), -10)
        for seed in UInt64(1)...400 {
            XCTAssertNil(OffensivePassFoul.rushedDiscard(qb: quarterback, rusher: edge, depth: 12.5, hasOutlet: true, seed: seed))
        }
    }

    func testLivePassPenaltiesReplayOrConsumeTheDownAndSurviveReload() throws {
        let clubs = Career(seed: 59_212).clubs
        var kinds = Set<OffensivePassFoul.Kind>()
        for offset in 1...320 where kinds.count < 3 || offset <= 72 {
            let home = clubs[offset % 32], away = clubs[(offset + 11) % 32]
            var simulator = try FootballGame(home: home, away: away, seed: UInt64(62_400 + offset))
            let events = simulator.finish().events
            for (index, play) in events.enumerated() {
                guard let flag = play.offensivePassFoul else { continue }
                XCTAssertTrue(play.offensiveUnit.contains(flag.offenderID))
                if let opponent = flag.opponentID { XCTAssertTrue(play.defensiveUnit.contains(opponent)) }
                if flag.declined {
                    XCTAssertNotEqual(play.kind, .offensivePenalty)
                    continue
                }
                if kinds.insert(flag.kind).inserted {
                    let saved = try JSONEncoder().encode(play)
                    XCTAssertEqual(try JSONDecoder().decode(PlayEvent.self, from: saved), play)
                }
                XCTAssertEqual(play.kind, .offensivePenalty)
                XCTAssertNil(play.pass)
                XCTAssertNil(play.tackle)
                XCTAssertEqual(play.yards, flag.enforcedYards(from: play.spot))
                XCTAssertTrue(play.film(name: String.init).chart.contains { $0.label == "Penalty" && $0.value.contains(flag.kind.call) })
                if flag.kind == .grounding && play.spot + play.yards == 0 {
                    XCTAssertEqual(play.points, 2)
                    continue
                }
                guard index + 1 < events.count else { continue }
                let next = events[index + 1]
                guard next.quarter == play.quarter && next.kind != .kickoff else { continue }
                let mark = play.spot + play.yards
                if flag.kind == .grounding && play.down == 4 {
                    XCTAssertNotEqual(next.offenseID, play.offenseID)
                    XCTAssertEqual(next.spot, 100 - mark)
                    XCTAssertEqual(next.down, 1)
                } else {
                    XCTAssertEqual(next.offenseID, play.offenseID)
                    XCTAssertEqual(next.spot, mark)
                    XCTAssertEqual(next.down, play.down + (flag.kind == .grounding ? 1 : 0))
                }
            }
        }
        XCTAssertEqual(kinds, [.interference, .ineligibleDownfield, .grounding])
    }
}
