import XCTest
@testable import PersonnelCore

final class KickingCornerTests: XCTestCase {
    func testTravelingUnitsChooseTheCornerForTheJobAcrossTheNickelThreshold() throws {
        var club = Career(seed: 76_214).clubs[0]
        let corners = club.depth(at: .cb)
        XCTAssertGreaterThanOrEqual(corners.count, 4)
        let outside = corners[0], gunner = corners[2], jammer = corners[3]
        // Receivers also compete for the outside punt-coverage jobs (#95). Plain receivers leave this choice to the corners.
        for i in club.players.indices where club.players[i].position == .wr {
            club.players[i].skills = Skills(power: 55, speed: 55, technique: 55, awareness: 55, hands: 55, stamina: 70)
        }
        for i in club.players.indices where club.players[i].position == .cb {
            let s: Skills
            switch club.players[i].id {
            case gunner.id: s = Skills(power: 68, speed: 96, technique: 76, awareness: 98, hands: 70, stamina: 70)
            case jammer.id: s = Skills(power: 90, speed: 72, technique: 78, awareness: 60, hands: 70, stamina: 70)
            default: s = Skills(power: 55, speed: 55, technique: 55, awareness: 55, hands: 55, stamina: 70)
            }
            club.players[i].skills = s
        }
        let four: [SpecialTeamsUnit] = [.puntCoverage, .puntReturn, .kickoffCoverage, .kickoffReturn]
        func unit(_ duty: SpecialTeamsUnit, _ roster: AvailableRoster, wear: [Int: Double] = [:]) -> [Athlete] {
            let specialist: Athlete
            switch duty {
            case .puntCoverage: specialist = roster.specialist(.p)
            case .kickoffCoverage: specialist = roster.specialist(.k)
            default: specialist = roster.byPosition[.wr]![0]
            }
            return roster.specialTeams(duty, specialist: specialist, wear: wear)
        }
        club.plan.nickelRate = 0.619
        let lower = try AvailableRoster(club)
        club.plan.nickelRate = 0.621
        var higher = try AvailableRoster(club)
        for duty in four {
            let a = unit(duty, lower), b = unit(duty, higher)
            XCTAssertEqual(a.map(\.id), b.map(\.id))
            XCTAssertEqual(Set(a.map(\.id)).count, 11)
        }
        XCTAssertEqual(unit(.puntCoverage, higher)[2].id, gunner.id)
        XCTAssertEqual(unit(.kickoffCoverage, higher)[1].id, gunner.id)
        XCTAssertEqual(unit(.puntReturn, higher)[1].id, jammer.id)
        XCTAssertEqual(unit(.kickoffReturn, higher)[9].id, jammer.id)
        XCTAssertEqual(unit(.puntCoverage, higher, wear: [gunner.id: 0.9])[2].id, jammer.id)
        club.plan.scrimmageLoad = [gunner.id: 1]
        XCTAssertEqual(unit(.puntCoverage, try AvailableRoster(club))[2].id, jammer.id)
        // Losing an outside corner promotes the former nickel. Losing his relief can require double duty.
        XCTAssertTrue(higher.withdraw(outside))
        XCTAssertEqual(unit(.puntCoverage, higher)[2].id, jammer.id)
        XCTAssertTrue(higher.withdraw(jammer))
        for duty in four {
            let after = unit(duty, higher)
            XCTAssertFalse(after.contains { $0.id == outside.id || $0.id == jammer.id })
            XCTAssertEqual(Set(after.map(\.id)).count, 11)
        }
        XCTAssertEqual(unit(.puntCoverage, higher)[2].id, gunner.id)
    }
}
