import XCTest
@testable import PersonnelCore

/// #197: a player unsigned since spring, or released at camp or in season, lowers his ask through the regular season.
/// Each spring starts a fresh ask. Since #9 and #10 the season opens where the spring rounds, draft and camp left it.
final class InSeasonAskTests: XCTestCase {
    /// Carry `players` unsigned out of a finished spring into week one of the next regular season.
    private func carriedIntoSeason(seed: UInt64, players pick: (Career, Int) -> [Athlete]) throws -> (game: Career, club: Int, players: [Athlete]) {
        var game = Career(seed: seed)
        let club = game.openings[0]
        try game.acceptJob(club)
        let players = pick(game, club)
        XCTAssertFalse(players.isEmpty)
        game.market?.phase = .freeAgency
        game.market?.round = 7
        game.market?.freeAgents = players
        try game.beginDraft()
        XCTAssertEqual(game.market?.unsignedSpringMarket?.players, Set(players.map(\.id)))
        game.year += 1
        game.week = 1
        game.market?.phase = .season
        game.market?.round = 0
        return (game, club, players)
    }

    private func richestFreeAgent(_ game: Career, _ club: Int) -> Athlete? {
        game.market?.freeAgents.max { a, b in
            let left = game.agentEvaluation(of: a, for: club).estimate, right = game.agentEvaluation(of: b, for: club).estimate
            return left == right ? a.id > b.id : left < right
        }
    }

    /// The share of his estimate a veteran unsigned since spring asks in week one.
    private let openingShare = LeagueMarket.askShare(stage: LeagueMarket.seasonOpeningStage)

    private func ask(_ game: Career, _ player: Athlete, club: Int) -> (target: Double, floor: Double) {
        let value = game.agentEvaluation(of: player, for: club)
        return (game.market!.acceptanceTarget(for: value), openingShare * Double(value.estimate))
    }

    func testAskFallsByEqualWeeklyStepsFromItsSeasonOpeningLevelToTheMinimumSalary() throws {
        let setup = try carriedIntoSeason(seed: 6184) { [richestFreeAgent($0, $1)].compactMap { $0 } }
        var game = setup.game
        let club = setup.club, players = setup.players
        let veteran = players[0]
        var targets: [Double] = []
        for week in 1...22 {
            game.week = week
            let (target, floor) = ask(game, veteran, club: club)
            XCTAssertGreaterThan(floor, 4 * 750, "the example needs an ask well above the minimum")
            let elapsed = Double(min(week - 1, 17)) / 17
            XCTAssertEqual(target, floor - (floor - 750) * elapsed, accuracy: 0.001, "week \(week)")
            targets.append(target)
        }

        XCTAssertEqual(targets[0], ask(game, veteran, club: club).floor, accuracy: 0.001, "week one opens where camp left the ask")
        for week in 2...18 { XCTAssertLessThan(targets[week - 1], targets[week - 2], "week \(week)") }
        for week in 18...22 { XCTAssertEqual(targets[week - 1], 750, accuracy: 0.001, "week \(week)") }

        // By the final regular-season week the agent accepts a one-year minimum salary.
        game.week = 18
        let value = game.agentEvaluation(of: veteran, for: club)
        let minimum = try Deal(annual: 750, years: 1, guaranteed: 0, shape: .even).starting(in: 18, guaranteeIsCash: true)
        XCTAssertGreaterThanOrEqual(Evaluation.appeal(of: minimum, to: veteran, club: game.clubs[club], value: value),
                                    game.market!.acceptanceTarget(for: value))
        game.week = 1
        let opening = game.agentEvaluation(of: veteran, for: club)
        XCTAssertLessThan(Evaluation.appeal(of: minimum, to: veteran, club: game.clubs[club], value: opening),
                          game.market!.acceptanceTarget(for: opening))
    }

    func testAgentCounterToTheGMFallsAsTheSeasonGoesOn() throws {
        // The example is a rich carried veteran no rival signs first. Rival rosters and cap room shift with every engine
        // change (a spring trade can leave a rival with an open spot and room), so the check is about the counter, not a
        // particular player or league.
        for seed: UInt64 in 6184...6189 { for rank in 0..<3 {
            let (start, club, players) = try carriedIntoSeason(seed: seed) { game, club in
                let pool = (game.market?.freeAgents ?? []).sorted { a, b in
                    let left = game.agentEvaluation(of: a, for: club).estimate, right = game.agentEvaluation(of: b, for: club).estimate
                    return left == right ? a.id < b.id : left > right
                }
                return pool.count > rank ? [pool[rank]] : []
            }
            let veteran = players[0]
            func counter(atWeek week: Int) throws -> Int? {
                var game = start
                game.week = week
                let exit = try XCTUnwrap(game.releaseOptions(for: veteran, club: club).first)
                try game.makeOffer(to: veteran.id, deal: try Deal(annual: 750, years: 1, guaranteed: 0, shape: .even), releasing: exit.id)
                try game.resolveMarketRound()
                guard game.market?.signings?[veteran.id] == nil else { return nil }
                return try XCTUnwrap(game.agentCounter(for: veteran.id, extending: false), "week \(week)").terms.annualOffer.originalAnnual
            }
            guard let early = try counter(atWeek: 2), let middle = try counter(atWeek: 4), let late = try counter(atWeek: 7) else { continue }
            XCTAssertLessThan(middle, early)
            XCTAssertLessThan(late, middle)
            return
        } }
        XCTFail("No carried veteran stayed unsigned long enough to check the agent's counter.")
    }

    func testCheapVeteranKeepsAnAskAlreadyBelowTheMinimum() throws {
        let setup = try carriedIntoSeason(seed: 6184) { game, club in
            (game.market?.freeAgents ?? []).filter { self.openingShare * Double(game.agentEvaluation(of: $0, for: club).estimate) < 750 }.prefix(1).map { $0 }
        }
        var game = setup.game
        let club = setup.club, players = setup.players
        let cheap = players[0]
        for week in [1, 9, 18] {
            game.week = week
            let (target, floor) = ask(game, cheap, club: club)
            XCTAssertLessThan(floor, 750)
            XCTAssertEqual(target, floor, accuracy: 0.001, "week \(week)")
        }
    }

    func testOnlyAPlayerUnsignedSinceSpringLowersHisAskInSeason() throws {
        let setup = try carriedIntoSeason(seed: 6184) { [richestFreeAgent($0, $1)].compactMap { $0 } }
        var game = setup.game
        let club = setup.club
        let other = try XCTUnwrap(Career(seed: 6184).market?.freeAgents.first { $0.position == .lb })
        game.market?.freeAgents.append(other)
        game.week = 9
        let value = game.agentEvaluation(of: other, for: club)
        XCTAssertNil(value.seasonAsk)
        XCTAssertEqual(game.market!.acceptanceTarget(for: value), 0.91 * Double(value.estimate), accuracy: 0.001)
    }

    func testNextSpringOpensWithAFreshAsk() throws {
        let setup = try carriedIntoSeason(seed: 6184) { [richestFreeAgent($0, $1)].compactMap { $0 } }
        var game = setup.game
        let club = setup.club, players = setup.players
        let veteran = players[0]
        game.week = 18
        XCTAssertEqual(ask(game, veteran, club: club).target, 750, accuracy: 0.001)
        game.week = 23
        game.market?.phase = .review
        try game.openRetention()
        try game.openFreeAgency()
        XCTAssertEqual(game.market?.round, 1)
        let value = game.agentEvaluation(of: veteran, for: club)
        XCTAssertNil(value.seasonAsk)
        XCTAssertEqual(game.market!.acceptanceTarget(for: value), 0.84 * Double(value.estimate), accuracy: 0.001)
    }

    // MARK: Players released after the spring market

    /// A rival's best-paid veteran, released by that club in the current phase.
    private func releaseRivalVeteran(_ game: inout Career, user: Int) throws -> Athlete {
        let rival = (user + 1) % game.clubs.count
        let veteran = try XCTUnwrap(game.clubs[rival].players.filter { $0.age >= 26 }.max { a, b in
            let left = game.market?.contracts[a.id]?.originalAnnual ?? 0, right = game.market?.contracts[b.id]?.originalAnnual ?? 0
            return left == right ? a.id > b.id : left < right
        })
        try game.release(veteran.id, from: rival)
        XCTAssertTrue(game.market?.freeAgents.contains { $0.id == veteran.id } == true)
        return veteran
    }

    func testAPlayerReleasedInSeasonLowersHisFreshAskFromHisReleaseWeek() throws {
        var game = Career(seed: 6184)
        let club = game.openings[0]
        try game.acceptJob(club)
        game.week = 6
        game.market?.newsWeek = 6
        let veteran = try releaseRivalVeteran(&game, user: club)
        var targets: [Double] = []
        for week in 6...22 {
            game.week = week
            let value = game.agentEvaluation(of: veteran, for: club)
            let fresh = 0.91 * Double(value.estimate)
            XCTAssertGreaterThan(fresh, 4 * 750, "the example needs an ask well above the minimum")
            XCTAssertNil(value.unsignedMarketNote)
            let target = game.market!.acceptanceTarget(for: value)
            XCTAssertEqual(target, fresh - (fresh - 750) * Double(min(week - 6, 12)) / 12, accuracy: 0.001, "week \(week)")
            targets.append(target)
        }
        XCTAssertEqual(targets[0], 0.91 * Double(game.agentEvaluation(of: veteran, for: club).estimate), accuracy: 0.001,
                       "the release week keeps his fresh ask")
        for i in 1...12 { XCTAssertLessThan(targets[i], targets[i - 1], "week \(6 + i)") }
        for i in 12...16 { XCTAssertEqual(targets[i], 750, accuracy: 0.001, "week \(6 + i)") }

        // A player the GM had passed over earlier in the season is unaffected by another's release.
        game.week = 12
        let other = try XCTUnwrap(game.market?.freeAgents.first { $0.id != veteran.id && $0.position == .lb })
        let fresh = game.agentEvaluation(of: other, for: club)
        XCTAssertEqual(game.market!.acceptanceTarget(for: fresh), 0.91 * Double(fresh.estimate), accuracy: 0.001)
    }

    func testAPlayerReleasedAfterTheRegularSeasonReachesTheMinimumTheNextWeek() throws {
        var game = Career(seed: 6184)
        let club = game.openings[0]
        try game.acceptJob(club)
        game.week = 20
        game.market?.newsWeek = 20
        let veteran = try releaseRivalVeteran(&game, user: club)
        let release = game.agentEvaluation(of: veteran, for: club)
        XCTAssertEqual(game.market!.acceptanceTarget(for: release), 0.91 * Double(release.estimate), accuracy: 0.001)
        game.week = 21
        XCTAssertEqual(game.market!.acceptanceTarget(for: game.agentEvaluation(of: veteran, for: club)), 750, accuracy: 0.001)
    }

    func testACampCutOpensTheSeasonAtHisCampAskAndLowersItFromWeekOne() throws {
        var game = Career(seed: 6184)
        let club = game.openings[0]
        try game.acceptJob(club)
        game.market?.phase = .camp
        game.market?.round = 7
        game.market?.newsYear = game.year + 1
        let veteran = try releaseRivalVeteran(&game, user: club)
        let atCamp = game.agentEvaluation(of: veteran, for: club)
        let campAsk = game.market!.acceptanceTarget(for: atCamp) / Double(atCamp.estimate)
        // After seven spring rounds and the draft, camp is the ninth period of free agency.
        XCTAssertEqual(campAsk, LeagueMarket.askShare(stage: 9), accuracy: 0.0001)
        game.year += 1
        game.week = 1
        game.market?.phase = .season
        game.market?.round = 0
        game.market?.newsYear = game.year
        var previous = Double.infinity
        for week in 1...18 {
            game.week = week
            let value = game.agentEvaluation(of: veteran, for: club)
            let start = campAsk * Double(value.estimate)
            XCTAssertGreaterThan(start, 4 * 750)
            let target = game.market!.acceptanceTarget(for: value)
            XCTAssertEqual(target, start - (start - 750) * Double(week - 1) / 17, accuracy: 0.001, "week \(week)")
            XCTAssertLessThan(target, previous)
            previous = target
        }
        XCTAssertEqual(previous, 750, accuracy: 0.001)
    }

    func testTheReleaseRecordIsSavedAndAnOlderSaveKeepsTheFreshAsk() throws {
        var game = Career(seed: 6184)
        let club = game.openings[0]
        try game.acceptJob(club)
        game.week = 4
        game.market?.newsWeek = 4
        let veteran = try releaseRivalVeteran(&game, user: club)
        XCTAssertEqual(game.market?.releasedFreeAgents?.players[veteran.id], ReleaseAsk(week: 4, round: 0))
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let disk = CareerDisk(directory: folder)
        try disk.save(game)
        XCTAssertEqual(try disk.load(game.id).market?.releasedFreeAgents, game.market?.releasedFreeAgents)

        // A career saved before the record existed has no release week: the player keeps his fresh ask until next spring.
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(game.market!)) as? [String: Any])
        XCTAssertNotNil(json.removeValue(forKey: "releasedFreeAgents"))
        var older = game
        older.market = try JSONDecoder().decode(LeagueMarket.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertNil(older.market?.releasedFreeAgents)
        for week in [4, 12, 18] {
            older.week = week
            let value = older.agentEvaluation(of: veteran, for: club)
            XCTAssertNil(value.seasonAsk)
            XCTAssertEqual(older.market!.acceptanceTarget(for: value), 0.91 * Double(value.estimate), accuracy: 0.001)
        }
    }

    func testTheGMAcceptsTheAgentCounterOnTheTermsItNamed() throws {
        var start = Career(seed: 6184)
        let club = start.openings[0]
        try start.acceptJob(club)
        // The example is a released veteran whom no rival signs first, so the agent answers the GM's low offer.
        let candidates = (1...8).flatMap { offset -> [(rival: Int, veteran: Athlete)] in
            let rival = (club + offset) % start.clubs.count
            return start.clubs[rival].players.filter { $0.age >= 26 }.sorted { a, b in
                let left = start.market?.contracts[a.id]?.originalAnnual ?? 0, right = start.market?.contracts[b.id]?.originalAnnual ?? 0
                return left == right ? a.id < b.id : left > right
            }.prefix(10).map { (rival, $0) }
        }
        for (rival, veteran) in candidates {
            var game = start
            game.week = 3
            game.market?.newsWeek = 3
            try game.release(veteran.id, from: rival)
            game.week = 8
            game.market?.newsWeek = 8
            guard let exit = game.releaseOptions(for: veteran, club: club).first else { continue }
            try game.makeOffer(to: veteran.id, deal: try Deal(annual: 750, years: 1, guaranteed: 0, shape: .even), releasing: exit.id)
            try game.resolveMarketRound()
            guard game.market?.signings?[veteran.id] == nil, let counter = game.agentCounter(for: veteran.id, extending: false) else { continue }
            let value = game.agentEvaluation(of: veteran, for: club, releasing: exit.id)
            XCTAssertGreaterThan(0.91 * Double(value.estimate), 4 * 750)
            XCTAssertLessThan(game.market!.acceptanceTarget(for: value), 0.91 * Double(value.estimate), "the ask has fallen since his release")
            try game.makeOffer(to: veteran.id, deal: counter.terms, releasing: exit.id)
            try game.resolveMarketRound()
            let signing = try XCTUnwrap(game.market?.signings?[veteran.id])
            XCTAssertEqual(signing.club, club)
            XCTAssertEqual(game.market?.contracts[veteran.id], signing.terms)
            XCTAssertEqual(signing.terms.originalAnnual, counter.terms.originalAnnual)
            XCTAssertEqual(signing.terms.guaranteed, counter.terms.guaranteed)
            XCTAssertNil(game.market?.releasedFreeAgents?.players[veteran.id], "a signing ends the release record")
            return
        }
        XCTFail("no released veteran reached a counteroffer")
    }

    func testEachSpringClearsTheReleaseRecord() throws {
        var game = Career(seed: 6184)
        let club = game.openings[0]
        try game.acceptJob(club)
        game.week = 10
        game.market?.newsWeek = 10
        let veteran = try releaseRivalVeteran(&game, user: club)
        XCTAssertNotNil(game.market?.releasedFreeAgents?.players[veteran.id])
        game.week = 23
        game.market?.phase = .review
        try game.openRetention()
        XCTAssertNil(game.market?.releasedFreeAgents)
        try game.openFreeAgency()
        let value = game.agentEvaluation(of: veteran, for: club)
        XCTAssertNil(value.seasonAsk)
        XCTAssertEqual(game.market!.acceptanceTarget(for: value), 0.84 * Double(value.estimate), accuracy: 0.001)
    }
}
