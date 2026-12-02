import XCTest
@testable import PersonnelCore

/// A rival's waiver and in-season upgrade screens judge its own starter by the same staff read as the newcomer,
/// never by a read with no film behind it.
final class RivalIncumbentReadTests: XCTestCase {
    /// A new career in which every rival held its current roster all of last season.
    private func newCareer(seed: UInt64, opening: Int) throws -> (Career, Int) {
        var game = Career(seed: seed)
        let user = game.openings[opening]
        try game.acceptJob(user)
        let target = game.market?.phase == .season ? game.year - 1 : game.year
        var members: [Int: Set<Int>] = [:]
        for club in game.clubs.indices where club != user { members[club] = Set(game.clubs[club].players.map(\.id)) }
        game.market?.lastRosterSeason = FiledRosterSeason(year: target, complete: false, playersByClub: members)
        return (game, user)
    }

    private func starters(_ game: Career, club: Int, at position: Position) -> [Athlete] {
        let team = game.clubs[club], seats = position.startingJobs(in: team.plan)
        let healthy = team.depth(at: position).filter { $0.weeksOut == 0 }
        let returning = game.market?.reserves?.injured[club]?.filter { $0.position == position } ?? []
        return Array(healthy.prefix(seats)) + returning
    }

    func testScreensCompareNewcomersWithTheStaffReadOfTheWeakestStarter() throws {
        for (seed, opening) in [(UInt64(684), 0), (918, 1)] {
            let (game, user) = try newCareer(seed: seed, opening: opening)
            let ledger = try XCTUnwrap(game.market)
            var rooms = 0, differentWithoutFilm = 0
            for club in game.clubs.indices where club != user {
                for position in Position.allCases {
                    let seats = position.startingJobs(in: game.clubs[club].plan)
                    let group = starters(game, club: club, at: position)
                    let read = game.weakestStarterRead(game.clubs[club], at: position, ledger: ledger)
                    guard group.count >= seats else {
                        XCTAssertNil(read)
                        continue
                    }
                    rooms += 1
                    // The club had these starters all last season, so its staff knows their overalls.
                    XCTAssertEqual(read, group.map(\.grade).sorted(by: >)[seats - 1], "\(club) \(position)")
                    XCTAssertEqual(read, group.map { game.staffGrade(of: $0, for: club) }.sorted(by: >)[seats - 1])
                    let blind = group.map { Evaluation.grade($0, observer: club) }.sorted(by: >)[seats - 1]
                    if blind != read { differentWithoutFilm += 1 }
                }
            }
            XCTAssertGreaterThan(rooms, 300)
            XCTAssertGreaterThan(differentWithoutFilm, rooms / 2, "A read without film would misjudge most of these starters.")
        }
    }

    func testInjuredStarterDueBackCountsWithHisStaffRead() throws {
        let (fresh, user) = try newCareer(seed: 918, opening: 1)
        var game = fresh
        let club = (user + 1) % game.clubs.count
        let starter = try XCTUnwrap(game.clubs[club].depth(at: .qb).first)
        game.clubs[club].players.removeAll { $0.id == starter.id }
        if game.market?.reserves == nil { game.market?.reserves = ReserveLists() }
        game.market?.reserves?.injured[club] = [starter]
        XCTAssertNotEqual(game.staffGrade(of: starter, for: club), game.staffGrade(of: try XCTUnwrap(game.clubs[club].depth(at: .qb).first), for: club))
        let ledger = try XCTUnwrap(game.market)
        let healthy = try XCTUnwrap(game.clubs[club].depth(at: .qb).first)
        XCTAssertEqual(game.weakestStarterRead(game.clubs[club], at: .qb, ledger: ledger),
                       max(game.staffGrade(of: starter, for: club), game.staffGrade(of: healthy, for: club)),
                       "The better of the two reads holds the only starting seat.")
    }
}
