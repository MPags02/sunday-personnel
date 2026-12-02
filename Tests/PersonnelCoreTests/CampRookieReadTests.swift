import XCTest
@testable import PersonnelCore

/// A rival invites an undrafted rookie to camp by comparing its staff's read of him with its staff's read of the
/// players already in the room, never by reads with no film behind them.
final class CampRookieReadTests: XCTestCase {
    /// A camp in which every rival held its current roster all of last season and one rookie is unsigned.
    private func camp(level: Double, at position: Position) throws -> (Career, Int, Athlete) {
        var game = Career(seed: 33_801)
        let user = game.openings[0]
        try game.acceptJob(user)
        let target = game.market?.phase == .season ? game.year - 1 : game.year
        var members: [Int: Set<Int>] = [:]
        for club in game.clubs.indices where club != user { members[club] = Set(game.clubs[club].players.map(\.id)) }
        game.market?.lastRosterSeason = FiledRosterSeason(year: target, complete: false, playersByClub: members)
        var board = try XCTUnwrap(game.draft)
        var prospect = try XCTUnwrap(board.board.first { $0.athlete.position == position })
        prospect.athlete.skills = Skills(power: level, speed: level, technique: level, awareness: level, hands: level, stamina: level)
        prospect.athlete.weeksOut = 0
        board.board = [prospect]
        game.draft = board
        game.market?.phase = .camp
        game.market?.round = 7
        game.market?.freeAgents = [prospect.athlete]
        return (game, user, prospect.athlete)
    }

    private func clears(_ rookie: Athlete, in room: [Athlete], at position: Position, read: (Athlete) -> Int) -> Bool {
        let grades = room.map(read).sorted(by: >)
        let boundary = grades.count < position.rosterSize ? 45 : grades[position.rosterSize - 1]
        let crowded = max(0, grades.count - position.rosterSize)
        return read(rookie) - boundary >= -6 + 5 * crowded
    }

    func testRivalInvitesARookieByItsStaffReadOfHimAndOfItsRoom() throws {
        var checked = 0, blindDiffers = 0
        for position in [Position.wr, .lb, .ot] {
            for level in stride(from: 44.0, through: 64.0, by: 4.0) {
                let (game, user, rookie) = try camp(level: level, at: position)
                let ledger = try XCTUnwrap(game.market)
                let searches = game.campRookieSearches(in: ledger, players: [rookie], user: user, limit: 90, exhibition: 1)
                for club in game.clubs where club.id != user && ledger.cap - ledger.committed(club) >= 750 {
                    let room = club.depth(at: position).filter { $0.weeksOut == 0 }
                    let invited = searches.contains { $0.club == club.id && $0.candidates.contains { $0.playerID == rookie.id } }
                    let staff = clears(rookie, in: room, at: position) { game.staffGrade(of: $0, for: club.id) }
                    let blind = clears(rookie, in: room, at: position) { Evaluation.grade($0, observer: club.id) }
                    if !staff { XCTAssertFalse(invited, "\(club.id) \(position) \(level)") }
                    if staff && game.evaluation(of: rookie, for: club.id).undraftedOffer != nil {
                        XCTAssertTrue(invited, "\(club.id) \(position) \(level)")
                    }
                    if staff != blind { blindDiffers += 1 }
                    checked += 1
                }
            }
        }
        XCTAssertGreaterThan(checked, 400)
        XCTAssertGreaterThan(blindDiffers, 5, "A read without film would invite a different set of rookies.")
    }
}
