import XCTest
@testable import PersonnelCore

/// #561: starters play a half of the preseason dress rehearsal, and the GM can rest his for the whole preseason.
final class PreseasonStartersTests: XCTestCase {
    private func camp(seed: UInt64 = 387) throws -> (Career, Int) {
        var game = Career(seed: seed)
        let club = game.openings[0]
        try game.acceptJob(club)
        game.market?.phase = .camp
        game.week = 23
        game.history = [SeasonFinish(year: game.year, champion: 1, runnerUp: 2, standings: Standings.table(game.schedule))]
        try game.completeCampRoster(for: club)
        return (game, club)
    }

    private func snaps(_ game: Career, _ ids: Set<Int>) -> Int {
        ids.map { game.preseasonStatistics?[$0]?.snaps ?? 0 }.reduce(0, +)
    }

    func testPlayersSatAtHalftimeTakeNoSecondHalfSnap() throws {
        let league = Career(seed: 64511)
        let home = league.clubs[0], away = league.clubs[1]
        let rest = [Career.preseasonStarters(of: home), Career.preseasonStarters(of: away)]
        XCTAssertGreaterThanOrEqual(rest[0].count, 18, "A full roster has a reserve behind nearly every starter")
        for (club, sitting) in zip([home, away], rest) {
            XCTAssertFalse(club.players.contains { sitting.contains($0.id) && [.k, .p].contains($0.position) })
        }
        var match = try FootballGame(home: home, away: away, seed: 99)
        match.plannedRest = rest
        let record = match.finish()
        let sitting = rest[0].union(rest[1])
        let first = record.events.filter { $0.quarter <= 2 }
        let second = record.events.filter { $0.quarter >= 3 }
        XCTAssertFalse(second.isEmpty)
        XCTAssertTrue(first.contains { !sitting.isDisjoint(with: $0.offensiveUnit) })
        for event in second {
            XCTAssertTrue(sitting.isDisjoint(with: event.offensiveUnit), "A rested starter played offense after halftime")
            XCTAssertTrue(sitting.isDisjoint(with: event.defensiveUnit), "A rested starter played defense after halftime")
            XCTAssertFalse(event.injuredID.map(sitting.contains) ?? false)
            XCTAssertFalse([event.passerID, event.carrierID, event.targetID].compactMap { $0 }.contains(where: sitting.contains))
        }

        var plain = try FootballGame(home: home, away: away, seed: 99)
        var same = try FootballGame(home: home, away: away, seed: 99)
        same.plannedRest = [[], []]
        XCTAssertTrue(plain.finish() == same.finish(), "A game with nobody to sit plays exactly as before")
    }

    func testStartersPlayAQuarterThenAHalfThenSitOut() throws {
        var (game, _) = try camp()
        XCTAssertNil(game.restPreseasonStarters)
        XCTAssertTrue(game.preseasonStarterPlan.contains("first half of game 2"))
        var shares: [Double] = []
        for _ in 1...3 {
            let starters = Set(game.clubs.flatMap { Career.preseasonStarters(of: $0) })
            let reserves = Set(game.clubs.flatMap { $0.players.filter { $0.weeksOut == 0 && ![.k, .p].contains($0.position) }.map(\.id) })
                .subtracting(starters)
            let before = (snaps(game, starters), snaps(game, reserves))
            try game.playPreseason()
            let starterWork = snaps(game, starters) - before.0
            let reserveWork = snaps(game, reserves) - before.1
            shares.append(Double(starterWork) / Double(starterWork + reserveWork))
        }
        XCTAssertGreaterThan(shares[0], 0.10, "Starters open the first game")
        XCTAssertLessThan(shares[0], 0.40, "Reserves take over after the first quarter")
        XCTAssertGreaterThan(shares[1], 0.30, "Starters play the first half of the second game")
        XCTAssertLessThan(shares[1], 0.62, "Reserves play its second half")
        XCTAssertLessThan(shares[2], 0.03, "Starters sit out the third game unless a camp injury leaves nobody behind them")
    }

    func testAQuarterOfWorkEndsAfterTheFirstQuarter() throws {
        let league = Career(seed: 64511)
        let home = league.clubs[2], away = league.clubs[3]
        let rest = [Career.preseasonStarters(of: home), Career.preseasonStarters(of: away)]
        var match = try FootballGame(home: home, away: away, seed: 7)
        match.plannedRest = rest
        match.restAfterQuarter = 1
        let record = match.finish()
        let sitting = rest[0].union(rest[1])
        XCTAssertTrue(record.events.contains { $0.quarter == 1 && !sitting.isDisjoint(with: $0.offensiveUnit) })
        for event in record.events where event.quarter >= 2 {
            XCTAssertTrue(sitting.isDisjoint(with: event.offensiveUnit) && sitting.isDisjoint(with: event.defensiveUnit))
        }
    }

    func testTheGMCanRestHisStartersForThePreseason() throws {
        var (game, user) = try camp()
        try game.setPreseasonRest(true)
        XCTAssertTrue(game.preseasonStarterPlan.contains("sit out"))
        let rivalClub = (user + 3) % 32
        let rivals = Career.preseasonStarters(of: game.clubs[rivalClub])
        let saved = try PropertyListDecoder().decode(Career.self, from: PropertyListEncoder().encode(game))
        XCTAssertEqual(saved.restPreseasonStarters, true)
        var rested = 0, team = 0
        for _ in 1...3 {
            // A camp practice injury just before a game can leave a group without a spare man, and one starter then plays.
            let mine = Career.preseasonStarters(of: game.clubs[user])
            let everyone = Set(game.clubs[user].players.map(\.id))
            XCTAssertGreaterThanOrEqual(mine.count, 14)
            let before = (snaps(game, mine), snaps(game, everyone))
            try game.playPreseason()
            rested += snaps(game, mine) - before.0
            team += snaps(game, everyone) - before.1
        }
        XCTAssertGreaterThan(team, 0)
        XCTAssertLessThan(Double(rested), 0.08 * Double(team), "Rested starters take almost no preseason snaps")
        XCTAssertGreaterThan(snaps(game, rivals), 0, "Rival starters still play")
        XCTAssertEqual(game.clubs[user].players.count, 53, "Resting moves nobody off the roster")

        try game.startNextSeason()
        XCTAssertThrowsError(try game.setPreseasonRest(false), "The choice belongs to camp")
    }
}
