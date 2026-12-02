import XCTest
@testable import PersonnelCore

/// When a rival makes room, it chooses the reserve to release by its staff's read of its own players,
/// never by a read with no film behind it.
final class RivalReserveReadTests: XCTestCase {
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

    /// The reserve a club keeps least: its read plus any development years, less the share of a starter's pay saved.
    private func leastRetained(_ players: [Athlete], at position: Position, ledger: LeagueMarket,
                               read: (Athlete) -> Int) -> Athlete? {
        func retention(_ player: Athlete) -> Double {
            let contract = ledger.contracts[player.id]!
            let savings = contract.current - (contract.releaseCharges.first ?? 0)
            let yearsToDevelop = player.age <= 25 ? min(3, contract.years - 1) : 0
            return Double(read(player) + yearsToDevelop) - min(4, 4 * Double(savings) / Double(position.starterSalary))
        }
        return players.min { retention($0) == retention($1) ? $0.id < $1.id : retention($0) < retention($1) }
    }

    func testRivalReleasesTheReserveItsStaffKeepsLeast() throws {
        for (seed, opening) in [(UInt64(684), 0), (918, 1)] {
            let (game, user) = try newCareer(seed: seed, opening: opening)
            let ledger = try XCTUnwrap(game.market)
            var rooms = 0, blindDiffers = 0
            for club in game.clubs where club.id != user {
                for position in Position.allCases {
                    let healthy = club.depth(at: position).filter { $0.weeksOut == 0 }
                    let seats = position.startingJobs(in: club.plan)
                    let reserves = position == .k || position == .p ? healthy : Array(healthy.dropFirst(seats))
                    let expendable = reserves.filter { game.canReleaseReserve($0, club: club, ledger: ledger) }
                    guard expendable.count >= 2 else { continue }
                    rooms += 1
                    let chosen = game.expendableReserve(at: position, healthy: healthy, seats: seats, club: club, ledger: ledger)
                    // The club had these players all last season, so its staff knows their overalls.
                    let staff = leastRetained(expendable, at: position, ledger: ledger) { game.staffGrade(of: $0, for: club.id) }
                    XCTAssertEqual(chosen?.id, staff?.id, "\(club.id) \(position)")
                    XCTAssertEqual(staff?.id, leastRetained(expendable, at: position, ledger: ledger, read: \.grade)?.id)
                    let blind = leastRetained(expendable, at: position, ledger: ledger) { Evaluation.grade($0, observer: club.id) }
                    if blind?.id != staff?.id { blindDiffers += 1 }
                }
            }
            XCTAssertGreaterThan(rooms, 100)
            XCTAssertGreaterThan(blindDiffers, rooms / 10, "A read without film would release a different reserve in many rooms.")
        }
    }

    func testSurplusReserveFromAnotherRoomIsTheOneItsStaffReadsLowest() throws {
        let (game, user) = try newCareer(seed: 684, opening: 0)
        let ledger = try XCTUnwrap(game.market)
        var checked = 0, blindDiffers = 0
        for club in game.clubs where club.id != user {
            for position in [Position.qb, .wr, .cb, .ot] {
                let spares = Position.allCases.filter { $0 != position }.compactMap { other -> Athlete? in
                    let backups = club.depth(at: other).filter { $0.weeksOut == 0 }.dropFirst(other.startingJobs(in: club.plan))
                    return game.expendableReserve(at: other, healthy: Array(backups), seats: 0, club: club, ledger: ledger)
                }
                guard spares.count >= 2 else { continue }
                checked += 1
                func lowest(_ read: (Athlete) -> Int) -> Athlete? {
                    spares.min { read($0) == read($1) ? $0.id < $1.id : read($0) < read($1) }
                }
                let staff = lowest { game.staffGrade(of: $0, for: club.id) }
                XCTAssertEqual(game.surplusReserve(covering: position, club: club, ledger: ledger)?.id, staff?.id)
                if lowest({ Evaluation.grade($0, observer: club.id) })?.id != staff?.id { blindDiffers += 1 }
            }
        }
        XCTAssertGreaterThan(checked, 60)
        XCTAssertGreaterThan(blindDiffers, 0, "A read without film would pick a different spare for some clubs.")
    }
}
