import Foundation
import XCTest
@testable import PersonnelCore

final class PocketClimbTests: XCTestCase {
    private func personnel() -> (PassMatchup, Athlete) {
        let club = Career(seed: 51832).clubs[8]
        var matchup = PassMatchup(quarterback: club.depth(at: .qb)[0], receiver: club.depth(at: .wr)[0],
                                  outlet: club.depth(at: .rb)[0], protection: 57, rush: 77, coverage: 65,
                                  attack: .protected, shell: .quarters)
        let edge = club.depth(at: .edge)[0], tackle = club.depth(at: .dt)[0]
        matchup.rushPersonnel = (edge, tackle)
        matchup.interiorRush = (83, 59)
        return (matchup, edge)
    }

    func testOnlyAnOpenInteriorBeatsTheEdgesSecondApproach() {
        let (matchup, edge) = personnel()
        func steps(edgeFirst: Bool, second: Double, release: Double) -> [Double] {
            let path = QuarterbackEscape(interiorFirst: !edgeFirst, edge: edgeFirst ? 2.1 : second,
                                         inside: edgeFirst ? second : 2.1, extra: .infinity, pressure: 2.1,
                                         matchup: matchup, firstRusher: edge)
            return (0..<128).compactMap { seed in
                path.climbToThrow(quarterback: matchup.quarterback, edge: edge, pocketDepth: 7.5,
                                  pressure: 2.1, closingTime: 0.32, firstRelease: release, seed: UInt64(seed))
            }
        }
        let open = steps(edgeFirst: true, second: 3.6, release: 2.75)
        XCTAssertFalse(open.isEmpty)
        XCTAssertLessThan(open.count, 128)
        XCTAssertTrue(open.allSatisfy { $0 >= 0.8 && $0 <= 1.9 })
        XCTAssertTrue(steps(edgeFirst: false, second: 3.6, release: 2.75).isEmpty)
        XCTAssertTrue(steps(edgeFirst: true, second: 2.68, release: 2.75).isEmpty)
        XCTAssertTrue(steps(edgeFirst: true, second: 5.1, release: 3.65).isEmpty)
        XCTAssertTrue(steps(edgeFirst: true, second: 3.6, release: 2.33).isEmpty)
    }

    func testStepKeepsPressureAndOriginalReadAndOldFilmDecodes() throws {
        let (matchup, _) = personnel()
        let plays = (0..<8192).map { Passing.resolve(matchup, seed: UInt64($0)) }
        let climbing = plays.filter { $0.pocketClimbYards != nil }
        XCTAssertFalse(climbing.isEmpty)
        XCTAssertTrue(climbing.allSatisfy {
            $0.pressured && $0.rushLane == .edge && $0.actionTime > $0.pressureTime &&
            $0.secondRead == nil && $0.scrambleLane == nil && $0.result != .scrambled && $0.result != .sacked
        })
        XCTAssertTrue(climbing.contains { $0.result == .caught })
        XCTAssertTrue(climbing.contains { $0.result == .incomplete || $0.result == .thrownAway })
        let film = try XCTUnwrap(climbing.first)
        let data = try JSONEncoder().encode(film)
        var old = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        old.removeValue(forKey: "pocketClimbYards")
        XCTAssertNil(try JSONDecoder().decode(PassEvidence.self, from: JSONSerialization.data(withJSONObject: old)).pocketClimbYards)
    }
}
