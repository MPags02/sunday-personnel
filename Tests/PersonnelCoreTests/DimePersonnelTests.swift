import Foundation
import XCTest
@testable import PersonnelCore

final class DimePersonnelTests: XCTestCase {
    func testPassingDownAndEligibleReceiversAffectTheRequestedPackage() throws {
        let clubs = Career(seed: 51_832).clubs
        let attackers = try AvailableRoster(clubs[0])
        var staff = clubs[1].plan
        staff.nickelRate = 0.62
        let wide = attackers.offensiveUnit(twoEnds: false, wear: [:])
        let heavy = attackers.offensiveUnit(twoEnds: true, wear: [:])
        func choice(_ players: [Athlete], _ down: Int, _ distance: Int, _ draw: Double) -> DefensivePackage {
            staff.package(against: players, quarter: 1, seconds: 400, margin: 0,
                          down: down, distance: distance, spot: 45, draw: draw)
        }
        XCTAssertEqual(choice(wide, 3, 9, 0.28), .dime)
        XCTAssertNotEqual(choice(wide, 3, 1, 0.28), .dime)
        XCTAssertNotEqual(choice(wide, 1, 10, 0.28), .dime)
        XCTAssertEqual(choice(wide, 1, 10, 0.055), .dime)
        XCTAssertNotEqual(choice(heavy, 1, 10, 0.055), .dime)
        XCTAssertEqual(choice(heavy, 3, 9, 0.28), .dime)
    }

    func testFourthCornerAndThirdSafetyCanCoverTheInsideReceiver() throws {
        let league = Career(seed: 51_832)
        let attackers = try AvailableRoster(league.clubs[0])
        for position in [Position.cb, .s] {
            var club = league.clubs[1]
            let depth = club.depth(at: position)
            let entering = depth[position == .cb ? 3 : 2].id
            let index = try XCTUnwrap(club.players.firstIndex(where: { $0.id == entering }))
            club.players[index].skills = Skills(power: 96, speed: 96, technique: 96, awareness: 96, hands: 96, stamina: 96)
            let defenders = try AvailableRoster(club)
            func formation(_ dime: Bool) -> Formation {
                Formation(attackers: attackers, defenders: defenders, nickel: true, heavy: false,
                          targetDraw: 0.64, leftEdge: false, offensiveWear: [:], defensiveWear: [:], requestDime: dime)
            }
            let ordinary = formation(false)
            let sub = formation(true)
            XCTAssertEqual(sub.personnel.dimeBack, position)
            XCTAssertEqual(sub.defense[5].id, entering)
            XCTAssertEqual(ordinary.defense[5].position, .lb)
            XCTAssertEqual(sub.defense.filter { $0.position == .cb || $0.position == .s }.count, 6)
            XCTAssertEqual(Set(sub.defense.map(\.id)).count, 11)
            for slot in sub.defense.indices where slot != 5 {
                XCTAssertEqual(sub.defense[slot].id, ordinary.defense[slot].id)
            }
            XCTAssertEqual(sub.target.id, sub.offense[9].id)
            XCTAssertEqual(sub.corner.id, entering)
            var draw = RandomSource(seed: 17)
            XCTAssertEqual(sub.coverageDuties(shell: .press, safetyDown: false, draw: &draw).short.id, entering)
        }
    }

    func testUnavailableReservesLeaveTheNaturalNickelLineupIntact() throws {
        let league = Career(seed: 51_832)
        let attackers = try AvailableRoster(league.clubs[0])
        var club = league.clubs[1]
        let available = Set((club.depth(at: .cb).prefix(3) + club.depth(at: .s).prefix(2)).map(\.id))
        for i in club.players.indices where [.cb, .s].contains(club.players[i].position) && !available.contains(club.players[i].id) {
            club.players[i].weeksOut = 4
        }
        let sub = Formation(attackers: attackers, defenders: try AvailableRoster(club), nickel: true, heavy: false,
                            targetDraw: 0.64, leftEdge: true, offensiveWear: [:], defensiveWear: [:], requestDime: true)
        XCTAssertTrue(sub.personnel.nickel)
        XCTAssertNil(sub.personnel.dimeBack)
        XCTAssertEqual(sub.defense[5].position, .lb)
    }

    func testOldCoordinatorReportOnlyAddsDimeEvidenceForNewSnaps() throws {
        let old = Data(#"{"snaps":100,"nickel":60,"dropbacks":45,"blitzes":11}"#.utf8)
        var calls = try JSONDecoder().decode(DefensiveCalls.self, from: old)
        XCTAssertNil(calls.dime)
        var observed = DefensiveCalls()
        observed.snaps = 50
        observed.nickel = 28
        observed.dime = .init(plays: 9, observed: 50)
        calls.add(observed)
        XCTAssertEqual(calls.nickel, 88)
        XCTAssertEqual(calls.snaps, 150)
        XCTAssertEqual(calls.dime?.observed, 50)
        XCTAssertEqual(calls.dime?.plays, 9)
    }
}
