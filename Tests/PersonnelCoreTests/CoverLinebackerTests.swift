import XCTest
@testable import PersonnelCore

final class CoverLinebackerTests: XCTestCase {
    private func team(coverUpgrade: Bool) throws -> (GameClub, [Int]) {
        let clubs = Career(seed: 64516).clubs
        var team = try XCTUnwrap(clubs.first { $0.depth(at: .lb).count >= 4 })
        let indices = team.players.indices.filter { team.players[$0].position == .lb }
        let coverGrades = coverUpgrade ? [55.0, 75.0, 90.0, 85.0] : [75.0, 75.0, 62.0, 60.0]
        for (rank, index) in indices.enumerated() {
            if rank >= coverGrades.count {
                team.players[index].weeksOut = 2
                continue
            }
            let coverage = coverGrades[rank]
            team.players[index].skills = Skills(power: 70, speed: coverage, technique: coverage,
                                                awareness: coverage, hands: 50, stamina: 70)
            team.players[index].weeksOut = 0
        }
        return (team, indices.prefix(4).map { team.players[$0].id })
    }

    private func nickelLinebackers(_ club: GameClub, wear: [Int: Double], load: [Int: Double],
                                   passingDown: Bool) throws -> [Int] {
        let roster = try AvailableRoster(club)
        var package = ScrimmagePersonnel(twoTightEnds: false, nickel: true)
        let offense = roster.offensiveUnit(twoEnds: false, wear: [:])
        let defense = roster.defensiveUnit(personnel: &package, against: offense, wear: wear,
                                           frontLoad: load, passingFront: passingDown)
        return defense[4...5].map(\.id)
    }

    func testPassingDownChoosesOnlyOneCoverReserveEvenWhenAnotherStarterNeedsRest() throws {
        var (club, ids) = try team(coverUpgrade: true)
        let wear = [ids[1]: 0.80]
        let load = [ids[1]: 1.0]

        XCTAssertEqual(try nickelLinebackers(club, wear: wear, load: load, passingDown: false), [ids[0], ids[2]])
        XCTAssertEqual(try nickelLinebackers(club, wear: wear, load: load, passingDown: true), [ids[2], ids[1]])
        XCTAssertEqual(try nickelLinebackers(club, wear: [ids[2]: 0.95], load: [:], passingDown: true), [ids[3], ids[1]])

        club.plan.gmLineup = true
        XCTAssertEqual(try nickelLinebackers(club, wear: wear, load: load, passingDown: true), Array(ids.prefix(2)))
    }

    func testPassingDownFallsBackToWorkloadWhenNoReserveImprovesCoverage() throws {
        let (club, ids) = try team(coverUpgrade: false)
        XCTAssertEqual(try nickelLinebackers(club, wear: [ids[1]: 0.80], load: [ids[1]: 1.0], passingDown: true),
                       [ids[0], ids[2]])
    }
}
