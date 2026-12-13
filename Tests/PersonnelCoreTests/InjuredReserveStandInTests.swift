import XCTest
@testable import PersonnelCore

/// #570: a rival whose starter is on injured reserve for weeks judges newcomers against the stand-in who is playing,
/// keeps looking for a replacement while he is away, and plays the men it adds where its own read puts them.
final class InjuredReserveStandInTests: XCTestCase {
    private func season(week: Int) throws -> (game: Career, user: Int) {
        var game = Career(seed: 918)
        let user = game.openings[1]
        try game.acceptJob(user)
        game.week = week
        for c in game.clubs.indices { for i in game.clubs[c].players.indices { game.clubs[c].players[i].weeksOut = 0 } }
        return (game, user)
    }

    /// Moves the quarterback the club's staff reads highest to injured reserve. Nil unless the staff reads him
    /// above every quarterback left on the roster, so the man who stays is a stand-in.
    private func reserveBestQuarterback(_ game: inout Career, club: Int, weeks: Int) -> (starter: Athlete, standIn: Athlete)? {
        let room = game.clubs[club].depth(at: .qb)
        let reads = room.map { game.staffGrade(of: $0, for: club) }
        guard room.count >= 2, let top = reads.max(), reads.filter({ $0 == top }).count == 1,
              var starter = room.first(where: { game.staffGrade(of: $0, for: club) == top }) else { return nil }
        starter.weeksOut = weeks
        game.clubs[club].players.removeAll { $0.id == starter.id }
        if game.market?.reserves == nil { game.market?.reserves = ReserveLists() }
        game.market?.reserves?.injured[club, default: []].append(starter)
        return (starter, game.clubs[club].depth(at: .qb)[0])
    }

    /// A capable quarterback unsigned since spring: late in the season his ask is close to the minimum salary.
    private func addVeteran(to game: inout Career) throws -> Athlete {
        let index = try XCTUnwrap(game.market?.freeAgents.firstIndex { $0.position == .qb && $0.age >= 27 })
        game.market?.freeAgents[index].skills = Skills(power: 92, speed: 80, technique: 95, awareness: 95, hands: 90, stamina: 90)
        let veteran = game.market!.freeAgents[index]
        game.market?.unsignedSpringMarket = UnsignedSpringMarket(year: game.year, round: 7, players: [veteran.id])
        return veteran
    }

    func testAStarterOnInjuredReserveForWeeksLeavesHisSeatToTheStandIn() throws {
        let (game, user) = try season(week: 15)
        var rooms = 0
        for rival in game.clubs.indices where rival != user {
            var away = game
            guard let (starter, standIn) = reserveBestQuarterback(&away, club: rival, weeks: 8) else { continue }
            rooms += 1
            let starterRead = away.staffGrade(of: starter, for: rival), standInRead = away.staffGrade(of: standIn, for: rival)
            XCTAssertGreaterThan(starterRead, standInRead)
            XCTAssertEqual(away.weakestStarterRead(away.clubs[rival], at: .qb, ledger: try XCTUnwrap(away.market)), standInRead,
                           "club \(rival): a newcomer has to beat the man who is playing")
            XCTAssertEqual(away.lostStarterReviews, [rival: [.qb]], "club \(rival): the club keeps looking while he is away")

            var back = game
            _ = reserveBestQuarterback(&back, club: rival, weeks: 1)
            XCTAssertEqual(back.weakestStarterRead(back.clubs[rival], at: .qb, ledger: try XCTUnwrap(back.market)), starterRead,
                           "club \(rival): a starter back after the coming game still holds his seat")
            XCTAssertTrue(back.lostStarterReviews.isEmpty)
        }
        XCTAssertGreaterThan(rooms, 20)
    }

    func testAReserveOnInjuredReserveStartsNoReview() throws {
        let (game, user) = try season(week: 15)
        var rooms = 0
        for rival in game.clubs.indices where rival != user {
            let room = game.clubs[rival].depth(at: .qb)
            let starterRead = game.staffGrade(of: room[0], for: rival)
            guard var reserve = room.dropFirst().first(where: { game.staffGrade(of: $0, for: rival) < starterRead }) else { continue }
            rooms += 1
            var trial = game
            reserve.weeksOut = 8
            trial.clubs[rival].players.removeAll { $0.id == reserve.id }
            if trial.market?.reserves == nil { trial.market?.reserves = ReserveLists() }
            trial.market?.reserves?.injured[rival, default: []].append(reserve)
            XCTAssertTrue(trial.lostStarterReviews.isEmpty, "club \(rival): the starter is still playing")
            XCTAssertEqual(trial.weakestStarterRead(trial.clubs[rival], at: .qb, ledger: try XCTUnwrap(trial.market)), starterRead)
        }
        XCTAssertGreaterThan(rooms, 20)
    }

    func testARivalSignsAndStartsAReplacementWhileItsQuarterbackIsOnInjuredReserve() throws {
        var (game, user) = try season(week: 15)
        let veteran = try addVeteran(to: &game)
        XCTAssertFalse(game.dueForUpgradeReview, "a healthy league has no review in week 15")
        var signed = 0
        for rival in game.clubs.indices where rival != user {
            var trial = game
            guard let (_, standIn) = reserveBestQuarterback(&trial, club: rival, weeks: 8) else { continue }
            let ledger = try XCTUnwrap(trial.market)
            let found = try trial.rivalReplacementSearches(in: ledger, priority: LeagueMarket.neutralListing(ledger.freeAgents), user: user)
            XCTAssertTrue(found.allSatisfy { $0.club == rival && $0.position == .qb }, "club \(rival)")
            guard found.contains(where: { $0.candidates.first?.playerID == veteran.id }) else { continue }
            try trial.resolveMarketRound(settlingWaivers: false)
            let depth = trial.clubs[rival].depth(at: .qb)
            guard let place = depth.firstIndex(where: { $0.id == veteran.id }) else { continue }
            signed += 1
            let read = trial.staffGrade(of: veteran, for: rival)
            XCTAssertGreaterThan(read, trial.staffGrade(of: standIn, for: rival))
            for ahead in depth.prefix(place) {
                XCTAssertGreaterThanOrEqual(trial.staffGrade(of: ahead, for: rival), read,
                                            "club \(rival): \(ahead.name) is listed ahead of a newcomer the staff reads higher")
            }
            XCTAssertEqual(depth.first { $0.weeksOut == 0 }?.id, veteran.id, "club \(rival): the replacement starts")
            if signed == 4 { break }
        }
        XCTAssertGreaterThan(signed, 0, "a club whose quarterback is on injured reserve signs the veteran")
    }

    func testAPromotedPracticeSquadQuarterbackIsSlottedByTheStaffRead() throws {
        var (game, user) = try season(week: 10)
        let index = try XCTUnwrap(game.market?.freeAgents.firstIndex { $0.position == .qb && $0.age <= 25 })
        let prospect = game.market!.freeAgents[index]
        var promoted = 0
        for rival in game.clubs.indices where rival != user {
            var trial = game
            guard (try? trial.signPracticePlayer(prospect.id, for: rival, waiting: [])) != nil,
                  let seat = trial.market?.reserves?.practice[rival]?.firstIndex(where: { $0.id == prospect.id }) else { continue }
            // He has grown on the practice squad into a better passer than the men ahead of him.
            trial.market?.reserves?.practice[rival]?[seat].skills = Skills(power: 92, speed: 80, technique: 95, awareness: 95, hands: 90, stamina: 90)
            for i in trial.clubs[rival].players.indices where trial.clubs[rival].players[i].position == .qb {
                trial.clubs[rival].players[i].weeksOut = 3
            }
            _ = try trial.prepareRivalRosters()
            let depth = trial.clubs[rival].depth(at: .qb)
            guard let place = depth.firstIndex(where: { $0.id == prospect.id }) else { continue }
            promoted += 1
            let read = trial.staffGrade(of: prospect, for: rival)
            for ahead in depth.prefix(place) {
                XCTAssertGreaterThanOrEqual(trial.staffGrade(of: ahead, for: rival), read, "club \(rival)")
            }
            if depth.allSatisfy({ $0.id == prospect.id || trial.staffGrade(of: $0, for: rival) < read }) {
                XCTAssertEqual(place, 0, "club \(rival): he stays ahead of lesser passers once they heal")
            }
        }
        XCTAssertGreaterThan(promoted, 10)
    }
}
