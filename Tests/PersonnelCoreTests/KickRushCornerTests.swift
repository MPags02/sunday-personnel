import XCTest
@testable import PersonnelCore

/// The field-goal and extra-point rush chooses its corners by the outside rush and the next defensive series (#96).
final class KickRushCornerTests: XCTestCase {
    private func club(_ skills: (Int, Athlete) -> Skills) throws -> (GameClub, [Athlete]) {
        var club = Career(seed: 76_214).clubs[0]
        let corners = club.depth(at: .cb)
        XCTAssertGreaterThanOrEqual(corners.count, 4)
        for i in club.players.indices where club.players[i].position == .cb {
            let rank = corners.firstIndex { $0.id == club.players[i].id }!
            club.players[i].skills = skills(rank, club.players[i])
        }
        return (club, club.depth(at: .cb))
    }

    private func level(_ v: Double) -> Skills { Skills(power: v, speed: v, technique: v, awareness: v, hands: v, stamina: 70) }

    func testRushRestsTheOutsideStartersForReserveCornersWhoCanRush() throws {
        let (club, corners) = try club { rank, _ in self.level(rank < 2 ? 70 : 62) }
        let rush = try AvailableRoster(club).specialTeams(.kickRush)
        XCTAssertEqual(rush.count, 11)
        XCTAssertEqual(Set(rush.map(\.id)).count, 11)
        let rushing = Set(rush[9...10].map(\.id))
        XCTAssertTrue(rush[9...10].allSatisfy { $0.position == .cb })
        XCTAssertFalse(rushing.contains(corners[0].id) || rushing.contains(corners[1].id),
                       "The two outside starters stay fresh for the next defensive series.")
        // Other rooms keep their own depth order.
        XCTAssertEqual(rush[0].id, club.depth(at: .dt)[0].id)
        XCTAssertEqual(rush[2].id, club.depth(at: .edge)[0].id)
    }

    func testRushKeepsAStarterWhoseRushSkillsMatter() throws {
        let (club, corners) = try club { rank, _ in rank == 1 ? Skills(power: 60, speed: 99, technique: 99, awareness: 60, hands: 60, stamina: 70)
                                                              : self.level(rank == 0 ? 70 : 62) }
        let rush = try AvailableRoster(club).specialTeams(.kickRush)
        XCTAssertTrue(rush[9...10].contains { $0.id == corners[1].id }, "His outside rush outweighs the rest.")
        XCTAssertFalse(rush[9...10].contains { $0.id == corners[0].id })
    }

    func testTiredOrMissingCornersAreReplacedFromTheRoom() throws {
        let (base, corners) = try club { rank, _ in self.level(rank < 2 ? 70 : 62) }
        let roster = try AvailableRoster(base)
        let fresh = roster.specialTeams(.kickRush).map(\.id)
        let reserve = try XCTUnwrap(fresh[9...10].first)
        let worn = roster.specialTeams(.kickRush, wear: [reserve: 3]).map(\.id)
        XCTAssertFalse(worn[9...10].contains(reserve), "A corner who just played the series gives way to a rested one.")
        XCTAssertEqual(Set(worn).count, 11)
        // With only the two starters healthy, both still rush.
        var thin = base
        for i in thin.players.indices where thin.players[i].position == .cb && thin.players[i].id != corners[0].id && thin.players[i].id != corners[1].id {
            thin.players[i].weeksOut = 2
        }
        let short = try AvailableRoster(thin).specialTeams(.kickRush)
        XCTAssertEqual(Set(short[9...10].map(\.id)), Set([corners[0].id, corners[1].id]))
        XCTAssertEqual(Set(short.map(\.id)).count, 11)
    }
}
