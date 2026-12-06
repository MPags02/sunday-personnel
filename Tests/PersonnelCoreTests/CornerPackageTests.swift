import Foundation
import XCTest
@testable import PersonnelCore

final class CornerPackageTests: XCTestCase {
    private var skill: Skills {
        Skills(power: 70, speed: 70, technique: 70, awareness: 70, hands: 70, stamina: 70)
    }

    func testAddingACornerKeepsOutsideAssignmentsAndRespectsInjuryAndDepthOrder() throws {
        let career = Career(seed: 64515)
        let offense = try AvailableRoster(career.clubs[3]).offensiveUnit(twoEnds: false, wear: [:])
        var club = career.clubs[4]
        for i in club.players.indices where club.players[i].position == .cb { club.players[i].skills = skill }
        let indices = club.players.indices.filter { club.players[$0].position == .cb }
        XCTAssertGreaterThanOrEqual(indices.count, 4)
        club.move(club.players[indices[2]].id, to: 0)
        let base = ScrimmagePersonnel(twoTightEnds: false, nickel: false)
        let nickel = ScrimmagePersonnel(twoTightEnds: false, nickel: true)
        func check(_ club: GameClub) throws {
            let ranks = club.depth(at: .cb).filter { $0.weeksOut == 0 }.map(\.id)
            let defense = try AvailableRoster(club)
            let two = defense.defensiveUnit(personnel: base, against: offense, wear: [:])
            let three = defense.defensiveUnit(personnel: nickel, against: offense, wear: [:])
            XCTAssertEqual(two[7...8].map(\.id), Array(ranks.prefix(2)))
            XCTAssertEqual(three[7...8].map(\.id), two[7...8].map(\.id))
            XCTAssertEqual(three[6].id, ranks[2])
            XCTAssertEqual(Set(three.map(\.id)).count, 11)
        }
        try check(club)
        let current = club.players.indices.filter { club.players[$0].position == .cb }
        club.players[current[0]].weeksOut = 2
        try check(club)
        for i in current.dropFirst(3) { club.players[i].weeksOut = 2 }
        let emergency = try AvailableRoster(club).defensiveUnit(personnel: nickel, against: offense, wear: [:])
        XCTAssertNotEqual(emergency[6].position, .cb)
        XCTAssertTrue(emergency[7...8].allSatisfy { $0.position == .cb })
        XCTAssertEqual(Set(emergency.map(\.id)).count, 11)
    }

    func testBigNickelUsesAReserveSafetyAndKeepsTheOutsideCornersAndBothDeepSafeties() throws {
        let career = Career(seed: 64515)
        let attackers = try AvailableRoster(career.clubs[3])
        var club = career.clubs[4]
        for i in club.players.indices where [.cb, .s].contains(club.players[i].position) {
            club.players[i].skills = skill
        }
        let corners = club.depth(at: .cb).map(\.id), safeties = club.depth(at: .s).map(\.id)
        func make(againstTwoEnds: Bool, club: GameClub, passing: Bool = false, dime: Bool = false) throws -> Formation {
            Formation(attackers: attackers, defenders: try AvailableRoster(club), nickel: true, heavy: againstTwoEnds,
                      targetDraw: 0.64, leftEdge: true, offensiveWear: [:], defensiveWear: [:], requestDime: dime,
                      passingFront: passing, nickelDraw: 0.39)
        }
        let big = try make(againstTwoEnds: true, club: club)
        XCTAssertEqual(big.personnel.nickelSafety, true)
        XCTAssertEqual(big.personnel.defenseSlots[6], .s)
        XCTAssertEqual(big.defense[6].id, safeties[2])
        XCTAssertEqual(big.defense[7...8].map(\.id), Array(corners.prefix(2)))
        XCTAssertEqual(big.defense[9...10].map(\.id), Array(safeties.prefix(2)))
        XCTAssertEqual(big.corner.id, safeties[2])
        XCTAssertFalse(big.personnel.emergencyPlayers?.contains(safeties[2]) ?? false)
        XCTAssertEqual(Set(big.defense.map(\.id)).count, 11)
        let saved = try JSONEncoder().encode(big.personnel)
        XCTAssertEqual(try JSONDecoder().decode(ScrimmagePersonnel.self, from: saved).defenseSlots[6], .s)
        let older = Data(#"{"twoTightEnds":true,"nickel":true}"#.utf8)
        XCTAssertEqual(try JSONDecoder().decode(ScrimmagePersonnel.self, from: older).defenseSlots[6], .cb)

        let wide = try make(againstTwoEnds: false, club: club)
        XCTAssertNil(wide.personnel.nickelSafety)
        XCTAssertEqual(wide.defense[6].id, corners[2])
        XCTAssertNil(try make(againstTwoEnds: true, club: club, passing: true).personnel.nickelSafety)
        XCTAssertNil(try make(againstTwoEnds: true, club: club, dime: true).personnel.nickelSafety)
        for i in club.players.indices where safeties.dropFirst(2).contains(club.players[i].id) {
            club.players[i].weeksOut = 2
        }
        let injured = try make(againstTwoEnds: true, club: club)
        XCTAssertNil(injured.personnel.nickelSafety)
        XCTAssertEqual(injured.defense[6].id, corners[2])
    }

    func testAnOutsideStarterCanMoveInsideWhenTheThirdCornerCanCarryHisWideout() throws {
        let career = Career(seed: 64512)
        var club = career.clubs[0]
        let offense = try AvailableRoster(career.clubs[1]).offensiveUnit(twoEnds: false, wear: [:])
        let corners = club.players.indices.filter { club.players[$0].position == .cb }
        for i in corners { club.players[i].skills = skill }
        club.players[corners[0]].skills = Skills(power: 89, speed: 55, technique: 85, awareness: 94, hands: 70, stamina: 70)
        club.players[corners[2]].skills = Skills(power: 56, speed: 94, technique: 76, awareness: 54, hands: 70, stamina: 70)
        let personnel = ScrimmagePersonnel(twoTightEnds: false, nickel: true)
        let nickel = try AvailableRoster(club).defensiveUnit(personnel: personnel, against: offense, wear: [:])
        XCTAssertEqual(nickel[6].id, club.players[corners[0]].id)
        XCTAssertEqual(nickel[7].id, club.players[corners[2]].id)
        XCTAssertEqual(nickel[8].id, club.players[corners[1]].id)
        club.plan.adaptation = 0.98
        let sameDefense = try AvailableRoster(club).defensiveUnit(personnel: personnel, against: offense, wear: [:])
        XCTAssertEqual(sameDefense.map(\.id), nickel.map(\.id))
    }

    func testDefensiveCallerCanUseAMarginalInsideMatchup() throws {
        let career = Career(seed: 64514)
        var club = career.clubs[1]
        let corners = club.players.indices.filter { club.players[$0].position == .cb }
        for i in corners { club.players[i].skills = skill }
        club.players[corners[0]].skills.awareness = 85
        club.players[corners[0]].skills.power = 95
        var offense = try AvailableRoster(career.clubs[0]).offensiveUnit(twoEnds: false, wear: [:])
        for i in 7...10 { offense[i].skills = skill }
        let nickel = ScrimmagePersonnel(twoTightEnds: false, nickel: true)
        func inside(_ club: GameClub) throws -> Int {
            try AvailableRoster(club).defensiveUnit(personnel: nickel, against: offense, wear: [:])[6].id
        }
        club.plan.adaptation = 0
        club.plan.defensiveAdaptation = 0
        XCTAssertEqual(try inside(club), club.players[corners[2]].id)
        club.plan.adaptation = 1
        XCTAssertEqual(try inside(club), club.players[corners[2]].id)
        club.plan.defensiveAdaptation = 1
        XCTAssertEqual(try inside(club), club.players[corners[0]].id)
        // A fast strong boundary matchup is the corresponding cost of the exchange.
        offense[7].skills = Skills(power: 70, speed: 99, technique: 99, awareness: 70, hands: 99, stamina: 70)
        XCTAssertEqual(try inside(club), club.players[corners[2]].id)
    }
}
