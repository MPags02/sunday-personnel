import XCTest
@testable import PersonnelCore

/// Camp cuts and practice choices start from the staff's overall read of each player, built on the film and
/// practice the club has of him, never from a read with no film behind it.
final class CampDepthReadTests: XCTestCase {
    func testCampScoreStartsFromTheClubsOverallRead() throws {
        let game = Career(seed: 918)
        let club = game.clubs[3]
        let player = try XCTUnwrap(club.players.first { $0.position == .lb })
        let skills = game.staffSkills(of: player, for: club.id)
        let role = PlayerRole.preferred(at: .lb, in: club.plan)
        for assessment in [55, 70, 85] {
            let expected = Double(role.estimate(player, baseline: assessment, read: skills))
                + Double(max(0, 25 - player.age)) * 0.65 - Double(min(6, player.weeksOut)) * 1.5
            XCTAssertEqual(CampDepth.score(player, club: club, film: nil, read: skills, assessment: assessment), expected, accuracy: 1e-9)
        }
    }

    /// A camp in which every rival held its current roster all of last season and carries extra bodies to cut.
    private func camp(seed: UInt64) throws -> (Career, Int) {
        var game = Career(seed: seed)
        let user = game.openings[0]
        try game.acceptJob(user)
        let target = game.market?.phase == .season ? game.year - 1 : game.year
        var members: [Int: Set<Int>] = [:]
        for club in game.clubs.indices where club != user { members[club] = Set(game.clubs[club].players.map(\.id)) }
        game.market?.lastRosterSeason = FiledRosterSeason(year: target, complete: false, playersByClub: members)
        var pool = try XCTUnwrap(game.market?.freeAgents)
        for club in game.clubs.indices where club != user {
            for _ in 0..<8 where !pool.isEmpty {
                let extra = pool.removeFirst()
                game.clubs[club].players.append(extra)
                game.market?.contracts[extra.id] = try Deal(annual: 750, years: 1, guaranteed: 0, shape: .even)
            }
        }
        game.market?.freeAgents = pool
        game.market?.phase = .camp
        return (game, user)
    }

    func testRivalCampCutsFollowTheStaffsOverallRead() throws {
        let (game, user) = try camp(seed: 684)
        let ledger = try XCTUnwrap(game.market)
        var checked = 0, blindDiffers = 0
        for id in game.clubs.indices where id != user {
            let club = game.clubs[id]
            let film = game.preseasonStatistics ?? [:]
            let returns = Dictionary(uniqueKeysWithValues: club.players.map { ($0.id, game.campReturnMerit($0, for: club, ledger: ledger)) })
            let reads = Dictionary(uniqueKeysWithValues: club.players.map { ($0.id, game.staffSkills(of: $0, for: id)) })
            let staff = Dictionary(uniqueKeysWithValues: club.players.map { ($0.id, game.staffGrade(of: $0, for: id)) })
            var withRead = try CampDepth(club: club, film: film, protected: [], returnMerit: returns, reads: reads, assessments: staff,
                                         pairsTightEnds: true, plansAhead: true)
            let kept = try withRead.affordableRoster(for: club, ledger: ledger, protected: [])
            var blind = try CampDepth(club: club, film: film, protected: [], returnMerit: returns, reads: reads, pairsTightEnds: true,
                                      plansAhead: true)
            if try blind.affordableRoster(for: club, ledger: ledger, protected: []) != kept { blindDiffers += 1 }
            var trial = game
            try trial.completeCampRoster(for: id)
            let original = Set(club.players.map(\.id))
            XCTAssertEqual(Set(trial.clubs[id].players.map(\.id)).intersection(original), kept, "club \(id)")
            checked += 1
            if checked == 10 { break }
        }
        XCTAssertEqual(checked, 10)
        XCTAssertGreaterThan(blindDiffers, 0, "A read without film would cut different players at some clubs.")
    }
}
