import XCTest
@testable import PersonnelCore

/// Rival roster decisions use each club's own scouting read of an outside player, never his hidden overall.
final class ScoutedRivalDecisionTests: XCTestCase {

    func testPreparedReplacementValuesMatchTheClubQuoteWithAndWithoutACut() throws {
        var game = Career(seed: 918)
        let club = try XCTUnwrap(game.openings.first)
        try game.acceptJob(club)
        game.market?.phase = .season
        game.week = 8
        let outgoing = try XCTUnwrap(game.clubs[club].depth(at: .wr).last)
        let positions: [Position] = [.wr, .te, .qb, .cb]
        let candidates = try positions.map { position in
            try XCTUnwrap(game.market?.freeAgents.first { $0.position == position })
        }

        for release in [nil, Optional(outgoing.id)] {
            let prepared = game.preparedClubValues(for: club, releasing: release)
            for player in candidates {
                let report = game.evaluation(of: player, for: club, releasing: release)
                let quote = prepared(player)
                XCTAssertEqual(quote.estimate, report.estimate, player.name)
                XCTAssertEqual(quote.projectedGrade, report.projectedGrade, player.name)
                XCTAssertEqual(quote.expectedRole, report.expectedRole, player.name)
                XCTAssertEqual(quote.undraftedOffer, report.undraftedOffer, player.name)
                XCTAssertEqual(quote.returnJob, report.returnJob, player.name)
                if player.position == .wr || player.position == .te {
                    XCTAssertNotNil(report.receiving)
                    XCTAssertNil(quote.receiving)
                }
            }
        }
    }

    /// The club's staff read of its weakest healthy starter, the comparison a rival's upgrade screens use.
    private func incumbentRead(_ game: Career, club: Int, at position: Position) -> Int? {
        let team = game.clubs[club], seats = position.startingJobs(in: team.plan)
        let healthy = team.depth(at: position).filter { $0.weeksOut == 0 }
        let returning = game.market?.reserves?.injured[club]?.filter { $0.position == position } ?? []
        let grades = (Array(healthy.prefix(seats)) + returning).map { game.staffGrade(of: $0, for: club) }.sorted(by: >)
        return grades.count < seats ? nil : grades[seats - 1]
    }

    /// Wider scouting margins make reads that differ widely from the hidden overall common enough to find.
    private func weakenScouting(_ game: inout Career, except user: Int) {
        for club in game.clubs.indices where club != user {
            guard let i = game.staffOffice?.staffs[club].firstIndex(where: { $0.role == .scouting }) else { continue }
            game.staffOffice?.staffs[club][i].evaluation = 0
        }
    }

    func testRivalClaimsAWaiverPlayerItsScoutsRateAsAnUpgradeWhateverHisHiddenOverall() throws {
        var game = Career(seed: 684)
        let user = game.openings[0]
        try game.acceptJob(user)
        weakenScouting(&game, except: user)
        let cheap = try Deal(annual: 750, years: 1, guaranteed: 0, shape: .even)
        // A rival whose read clears both of its screens, while the hidden overall would fail the first one.
        var found: (rival: Int, former: Int, player: Athlete)?
        search: for rival in game.clubs.indices where rival != user {
            for former in game.clubs.indices where former != user && former != rival {
                for var player in game.clubs[former].players where player.weeksOut == 0 {
                    guard let incumbent = incumbentRead(game, club: rival, at: player.position),
                          player.grade + 8 < incumbent + 6,
                          game.staffGrade(of: player, for: rival) + 8 >= incumbent + 6 else { continue }
                    player.age = 23
                    var trial = game
                    let slot = trial.clubs[former].players.firstIndex { $0.id == player.id }!
                    trial.clubs[former].players[slot].age = 23
                    trial.market?.contracts[player.id] = cheap
                    let value = trial.evaluation(of: player, for: rival)
                    guard value.projectedGrade >= Double(incumbent) + 6.5, value.expectedRole >= 0.65 else { continue }
                    game = trial
                    found = (rival, former, player)
                    break search
                }
            }
        }
        let (rival, former, player) = try XCTUnwrap(found)
        // Give the rival an open roster spot and cap room, and the first waiver priority.
        if game.clubs[rival].players.count >= 53 {
            let spare = try XCTUnwrap(game.clubs[rival].players.last { $0.position != player.position })
            game.clubs[rival].players.removeAll { $0.id == spare.id }
        }
        game.market?.dead[rival] = []
        try game.release(player.id, from: former)
        XCTAssertTrue(game.market?.reserves?.waivers.contains { $0.id == player.id } == true)
        game.market?.reserves?.openingPriority = [rival] + game.clubs.indices.filter { $0 != rival }
        XCTAssertEqual(game.waiverPriority.first, rival)
        game.settleWaivers()
        XCTAssertTrue(game.clubs[rival].players.contains { $0.id == player.id },
                      "The rival's own read makes him an upgrade, so it claims him with the first priority.")
    }

    func testInSeasonUpgradeSearchDoesNotDependOnTheOrderOfTheFreeAgentList() throws {
        var game = Career(seed: 918)
        let user = game.openings[1]
        try game.acceptJob(user)
        weakenScouting(&game, except: user)
        game.week = 5
        let ledger = try XCTUnwrap(game.market)
        let byTruth = ledger.freeAgents.sorted { $0.grade == $1.grade ? $0.id < $1.id : $0.grade > $1.grade }
        let truthOrder = try game.rivalReplacementSearches(in: ledger, priority: byTruth, user: user)
        let reversed = try game.rivalReplacementSearches(in: ledger, priority: byTruth.reversed(), user: user)
        let byID = try game.rivalReplacementSearches(in: ledger, priority: ledger.freeAgents.sorted { $0.id < $1.id }, user: user)
        XCTAssertFalse(truthOrder.isEmpty, "The example needs at least one rival search.")
        func summary(_ searches: [RivalMarketSearch]) -> [String] {
            searches.map { s in "\(s.club):\(s.position):" + s.candidates.map { "\($0.playerID)/\($0.deal)/\($0.releasing ?? -1)" }.joined(separator: ",") }
        }
        XCTAssertEqual(summary(reversed), summary(truthOrder))
        XCTAssertEqual(summary(byID), summary(truthOrder))
    }

    func testInSeasonUpgradeSearchConsidersAFreeAgentItsScoutsRateHighWhateverHisHiddenOverall() throws {
        var game = Career(seed: 918)
        let user = game.openings[1]
        try game.acceptJob(user)
        weakenScouting(&game, except: user)
        game.week = 5
        let minimum = try Deal(annual: 750, years: 2, guaranteed: 0, shape: .even)
        // A full rival with cap room whose read of an outside player clears its screens by a wide margin,
        // while his hidden overall fails the first screen.
        var found: (rival: Int, player: Athlete)?
        search: for rival in game.clubs.indices where rival != user && game.clubs[rival].players.count == 53 {
            for other in game.clubs.indices where other != user && other != rival {
                for player in game.clubs[other].players where player.weeksOut == 0 && player.age >= 26 {
                    guard let incumbent = incumbentRead(game, club: rival, at: player.position),
                          player.grade + 8 < incumbent + 6,
                          game.staffGrade(of: player, for: rival) + 8 >= incumbent + 6 else { continue }
                    var trial = game
                    trial.clubs[other].players.removeAll { $0.id == player.id }
                    trial.market?.contracts[player.id] = nil
                    trial.market?.freeAgents = [player]
                    trial.market?.dead[rival] = []
                    for p in trial.clubs[rival].players { trial.market?.contracts[p.id] = minimum }
                    let value = trial.evaluation(of: player, for: rival)
                    guard value.projectedGrade >= Double(incumbent) + 6.5, value.expectedRole >= 0.65 else { continue }
                    game = trial
                    found = (rival, player)
                    break search
                }
            }
        }
        let (rival, player) = try XCTUnwrap(found)
        let ledger = try XCTUnwrap(game.market)
        let searches = try game.rivalReplacementSearches(in: ledger, priority: ledger.freeAgents, user: user)
        XCTAssertEqual(searches.first { $0.club == rival }?.candidates.first?.playerID, player.id,
                       "The rival's own read makes him a clear upgrade.")
    }

    /// One expiring rival player at retention, with a cheap tag price and no ordinary retention draw.
    private func retentionStar(skill: Double, wantsTrueGradeAtLeast86: Bool) throws -> (Career, Int, Athlete)? {
        var base = Career(seed: 918)
        let user = base.openings[1]
        try base.acceptJob(user)
        for club in base.clubs.indices where club != user {
            for slot in base.clubs[club].players.indices where base.clubs[club].players[slot].position == .wr {
                var game = base
                let level = skill
                game.clubs[club].players[slot].skills = Skills(power: level, speed: level, technique: level,
                                                               awareness: level, hands: level, stamina: level)
                let star = game.clubs[club].players[slot]
                // The club knows its own receiver (#239). A read with no film behind it falls on the other side of 86.
                let read = game.staffGrade(of: star, for: club), blind = Evaluation.grade(star, observer: club)
                let wanted = read == star.grade && (wantsTrueGradeAtLeast86 ? (star.grade >= 86 && blind < 86 && blind >= 80)
                                                                            : (star.grade < 86 && star.grade >= 80 && blind >= 86))
                guard wanted else { continue }
                var old = try Deal(annual: 750, years: 1, guaranteed: 750, shape: .even)
                old.payYear()
                game.market?.contracts = [star.id: old]
                game.market?.dead[club] = []
                game.market?.rights = [star.id: club]
                game.market?.tagged = []
                game.market?.phase = .retention
                game.market?.frozenTagPrices = ["WR": 1_000]
                for seed in 1...100 {
                    var draw = RandomSource(seed: UInt64(seed))
                    if draw.unit() >= 0.57 { game.random = RandomSource(seed: UInt64(seed)); break }
                }
                return (game, club, star)
            }
        }
        return nil
    }

    func testRivalConsidersTheTagOnItsOwnReadOfAnExpiringStar() throws {
        var example: (Career, Int, Athlete)?
        for skill in stride(from: 80.0, through: 99.0, by: 1.0) {
            example = try retentionStar(skill: skill, wantsTrueGradeAtLeast86: true)
            if example != nil { break }
        }
        var (game, club, star) = try XCTUnwrap(example, "A rival's own 86+ receiver whom a read with no film puts below 86.")
        try game.openFreeAgency()
        XCTAssertEqual(game.market?.taggedPlayers?[club], star.id)
    }

    func testRivalDoesNotTagAStarItsScoutsReadBelowTheTagLine() throws {
        var example: (Career, Int, Athlete)?
        for skill in stride(from: 78.0, through: 96.0, by: 1.0) {
            example = try retentionStar(skill: skill, wantsTrueGradeAtLeast86: false)
            if example != nil { break }
        }
        var (game, club, star) = try XCTUnwrap(example, "A rival's own sub-86 receiver whom a read with no film puts at 86+.")
        // The same player would be tagged if the club rated him at 86 or better.
        try game.openFreeAgency()
        XCTAssertNil(game.market?.taggedPlayers?[club])
        XCTAssertFalse(game.market!.news.contains { $0.contains(star.name) && $0.contains("used its franchise tag") })
    }

    func testRivalGivesItsOneTagToTheExpiringStarItsScoutsRateHighest() throws {
        var game = Career(seed: 918)
        let user = game.openings[1]
        try game.acceptJob(user)
        weakenScouting(&game, except: user)
        // Two expiring receivers the rival knows at 86 or better (#239), in the opposite order of a read with no film.
        var found: (club: Int, preferred: Athlete, other: Athlete)?
        search: for club in game.clubs.indices where club != user {
            let slots = Array(game.clubs[club].players.indices.filter { game.clubs[club].players[$0].position == .wr }.prefix(4))
            for a in slots { for b in slots where b != a {
                for level in stride(from: 84.0, through: 97.0, by: 1.0) { for gap in [1.0, 2.0, 3.0] {
                    var trial = game
                    trial.clubs[club].players[a].skills = Skills(power: level, speed: level, technique: level, awareness: level, hands: level, stamina: level)
                    let high = level + gap
                    trial.clubs[club].players[b].skills = Skills(power: high, speed: high, technique: high, awareness: high, hands: high, stamina: high)
                    let pa = trial.clubs[club].players[b], pb = trial.clubs[club].players[a]
                    let ra = trial.staffGrade(of: pa, for: club), rb = trial.staffGrade(of: pb, for: club)
                    guard pa.grade > pb.grade, ra == pa.grade, rb == pb.grade, pb.grade >= 86,
                          Evaluation.grade(pa, observer: club) < Evaluation.grade(pb, observer: club) else { continue }
                    game = trial
                    found = (club, pa, pb)
                    break search
                } }
            } }
        }
        let (club, preferred, other) = try XCTUnwrap(found)
        var old = try Deal(annual: 750, years: 1, guaranteed: 750, shape: .even)
        old.payYear()
        game.market?.contracts = [preferred.id: old, other.id: old]
        game.market?.dead[club] = []
        game.market?.rights = [preferred.id: club, other.id: club]
        game.market?.tagged = []
        game.market?.phase = .retention
        game.market?.frozenTagPrices = ["WR": 1_000]
        // No ordinary retention for either player, so the tag decides.
        for seed in 1...1_000 {
            var draw = RandomSource(seed: UInt64(seed))
            if draw.unit() >= 0.57 && draw.unit() >= 0.57 { game.random = RandomSource(seed: UInt64(seed)); break }
        }
        try game.openFreeAgency()
        XCTAssertEqual(game.market?.taggedPlayers?[club], preferred.id)
        XCTAssertTrue(game.market!.freeAgents.contains { $0.id == other.id })
    }

    func testCampFillChoosesTheSamePlayerWhateverTheOrderOfThePool() throws {
        var game = Career(seed: 918)
        let user = game.openings[1]
        try game.acceptJob(user)
        let ledger = try XCTUnwrap(game.market)
        let byTruth = ledger.freeAgents.sorted { $0.grade == $1.grade ? $0.id < $1.id : $0.grade > $1.grade }
        var shuffled = byTruth
        var random = RandomSource(seed: 77)
        for i in shuffled.indices.reversed() where i > 0 { shuffled.swapAt(i, random.integer(0...i)) }
        var checked = 0
        for club in game.clubs.indices where club != user {
            for position in Position.allCases where byTruth.contains(where: { $0.position == position }) {
                let first = try game.campSigning(at: position, for: game.clubs[club], ledger: ledger, pool: byTruth,
                                                 excluding: [], budget: 5_000)
                let second = try game.campSigning(at: position, for: game.clubs[club], ledger: ledger, pool: shuffled,
                                                  excluding: [], budget: 5_000)
                XCTAssertEqual(first.map { byTruth[$0.index].id }, second.map { shuffled[$0.index].id })
                XCTAssertEqual(first?.terms, second?.terms)
                if first != nil { checked += 1 }
            }
            if checked >= 12 { break }
        }
        XCTAssertGreaterThan(checked, 0)
    }
}
