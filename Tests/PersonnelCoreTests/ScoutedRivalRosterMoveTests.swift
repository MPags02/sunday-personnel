import XCTest
@testable import PersonnelCore

/// Rival trade needs and roster moves judge the club's own players, newcomers included, by their true ratings (#237, #239),
/// and other players only by the club's own scouting read.
final class ScoutedRivalRosterMoveTests: XCTestCase {
    private func level(_ value: Double) -> Skills {
        Skills(power: value, speed: value, technique: value, awareness: value, hands: value, stamina: value)
    }

    private func newCareer() throws -> (Career, Int) {
        var game = Career(seed: 918)
        let user = game.openings[1]
        try game.acceptJob(user)
        if game.market?.reserves == nil { game.market?.reserves = ReserveLists() }
        return (game, user)
    }

    func testTradeNeedNamesTheStarterTheClubsStaffRatesWeakest() throws {
        let (game, user) = try newCareer()
        let contract = try Deal(annual: 1_000, years: 2, guaranteed: 0, shape: .even)
        var found: (career: Career, club: Int, weakest: Athlete, other: Athlete)?
        search: for club in game.clubs.indices where club != user {
            for position in Position.allCases where position.startingJobs(in: game.clubs[club].plan) >= 2 {
                let starters = game.clubs[club].depth(at: position).prefix(2).map(\.id)
                for value in stride(from: 52.0, through: 61.0, by: 1.0) { for gap in [1.0, 2.0, 3.0] {
                    var trial = game
                    trial.market?.reserves?.practice[club] = []
                    for i in trial.clubs[club].players.indices {
                        let p = trial.clubs[club].players[i]
                        trial.clubs[club].players[i].weeksOut = 0
                        trial.market?.contracts[p.id] = contract
                        // Every other room is strong and the bench here is weak, so this one need stands out.
                        if p.position != position { trial.clubs[club].players[i].skills = level(92) }
                        else if !starters.contains(p.id) { trial.clubs[club].players[i].skills = level(40) }
                    }
                    for (id, skill) in zip(starters, [value, value + gap]) {
                        let i = trial.clubs[club].players.firstIndex { $0.id == id }!
                        trial.clubs[club].players[i].skills = level(skill)
                    }
                    let pair = starters.map { id in trial.clubs[club].players.first { $0.id == id }! }
                    // The club knows its own starters: pair[0] is truly the weaker one, though a read with no film
                    // behind it would say the opposite.
                    let r0 = trial.staffGrade(of: pair[0], for: club), r1 = trial.staffGrade(of: pair[1], for: club)
                    let b0 = Evaluation.grade(pair[0], observer: club), b1 = Evaluation.grade(pair[1], observer: club)
                    guard trial.clubs[club].depth(at: position).prefix(2).map(\.id) == starters,
                          r0 == pair[0].grade, r1 == pair[1].grade, pair[0].grade < pair[1].grade, b0 > b1, r0 <= 60 else { continue }
                    found = (trial, club, pair[0], pair[1])
                    break search
                } }
            }
        }
        let (career, club, weakest, other) = try XCTUnwrap(found)
        let need = try XCTUnwrap(career.rivalTradeNeed(for: club))
        XCTAssertEqual(need.position, weakest.position)
        XCTAssertTrue(need.reason.contains("challenge \(weakest.name)"), need.reason)
        XCTAssertFalse(need.reason.contains(other.name))
    }

    func testReturningPlayerTakesTheRankTheClubsStaffReadGivesHim() throws {
        let (game, user) = try newCareer()
        var found: (career: Career, club: Int, player: Athlete, rank: Int)?
        search: for club in game.clubs.indices where club != user {
            for position in Position.allCases {
                let depth = game.clubs[club].depth(at: position)
                guard depth.count >= 3 else { continue }
                for player in depth.dropFirst() {
                    let rest = depth.filter { $0.id != player.id }
                    // The club judges its own players, newcomers included, by their true ratings (#237, #239).
                    XCTAssertTrue(depth.allSatisfy { game.staffGrade(of: $0, for: club) == $0.grade })
                    let read = game.staffGrade(of: player, for: club)
                    let byRead = rest.filter { game.staffGrade(of: $0, for: club) > read }.count
                    let blind = rest.filter { Evaluation.grade($0, observer: club) > Evaluation.grade(player, observer: club) }.count
                    guard byRead != blind else { continue }
                    var trial = game
                    trial.clubs[club].players.removeAll { $0.id == player.id }
                    trial.market?.reserves?.injured[club] = [player]
                    found = (trial, club, player, byRead)
                    break search
                }
            }
        }
        var (career, club, player, rank) = try XCTUnwrap(found)
        XCTAssertLessThan(career.clubs[club].players.count, 53)
        _ = try career.prepareRivalRosters()
        XCTAssertEqual(career.clubs[club].depth(at: player.position).firstIndex { $0.id == player.id }, rank)
    }

    func testRivalPromotesThePracticePlayerItsStaffRatesHighest() throws {
        let (game, user) = try newCareer()
        var found: (career: Career, club: Int, preferred: Athlete)?
        search: for club in game.clubs.indices where club != user {
            let others = game.clubs.indices.filter { $0 != user && $0 != club }
            let quarterbacks = others.flatMap { id in game.clubs[id].players.filter { $0.position == .qb }.map { (club: id, player: $0) } }
            for a in quarterbacks.prefix(24) { for b in quarterbacks.prefix(24) where a.player.id < b.player.id {
                let ra = game.staffGrade(of: a.player, for: club), rb = game.staffGrade(of: b.player, for: club)
                guard (ra > rb) != (a.player.grade > b.player.grade), ra != rb, a.player.grade != b.player.grade else { continue }
                var trial = game
                trial.clubs[a.club].players.removeAll { $0.id == a.player.id }
                trial.clubs[b.club].players.removeAll { $0.id == b.player.id }
                trial.market?.contracts[a.player.id] = nil
                trial.market?.contracts[b.player.id] = nil
                trial.market?.reserves?.practice[club] = [a.player, b.player]
                // Every quarterback on the active roster is out, and the roster has an open spot.
                for i in trial.clubs[club].players.indices where trial.clubs[club].players[i].position == .qb {
                    trial.clubs[club].players[i].weeksOut = 1
                }
                if trial.clubs[club].players.count >= 53 {
                    let spare = trial.clubs[club].players.last { $0.position != .qb }!
                    trial.clubs[club].players.removeAll { $0.id == spare.id }
                }
                // On the club's practice squad they are its own players, so it promotes by true rating.
                found = (trial, club, a.player.grade > b.player.grade ? a.player : b.player)
                break search
            } }
        }
        var (career, club, preferred) = try XCTUnwrap(found)
        _ = try career.prepareRivalRosters()
        XCTAssertTrue(career.clubs[club].players.contains { $0.id == preferred.id })
        XCTAssertEqual(career.market?.reserves?.practice[club]?.count, 1)
    }

    func testRivalPlacesATradedArrivalWhereItsStaffReadRanksHim() throws {
        let (game, user) = try newCareer()
        var found: (career: Career, rival: Int, player: Athlete, rank: Int)?
        search: for rival in game.clubs.indices where rival != user {
            for player in game.clubs[user].players where player.weeksOut == 0 {
                guard let wanted = game.clubs[rival].depth(at: player.position).last else { continue }
                let rest = game.clubs[rival].depth(at: player.position).filter { $0.id != wanted.id }
                // Before the trade the rival only reads him. Once he arrives he is its own player and it knows him (#239).
                let read = game.staffGrade(of: player, for: rival)
                let byRead = rest.filter { game.staffGrade(of: $0, for: rival) >= read }.count
                let byTruth = rest.filter { $0.grade >= player.grade }.count
                guard byRead != byTruth else { continue }
                let trade = TradeProposal(id: 1, buyer: user, seller: rival, offered: TradeAssets(players: [player.id]),
                                          wanted: TradeAssets(players: [wanted.id]), year: game.year, week: game.week)
                var trial = game
                guard (try? trial.submitTrade(trade)) != nil else { continue }
                found = (trial, rival, player, byTruth)
                break search
            }
        }
        let (career, rival, player, rank) = try XCTUnwrap(found)
        XCTAssertEqual(career.staffGrade(of: player, for: rival), player.grade)
        XCTAssertEqual(career.clubs[rival].depth(at: player.position).firstIndex { $0.id == player.id }, rank)
    }
}
