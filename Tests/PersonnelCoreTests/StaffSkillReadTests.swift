import XCTest
@testable import PersonnelCore

/// Scheme fit, role projections, camp choices and player-card notes use the club's read of each skill,
/// never a player's true skills.
final class StaffSkillReadTests: XCTestCase {
    /// A new career, with the club after the GM's holding its whole current roster from last season.
    private func newCareer() throws -> (Career, Int) {
        var game = Career(seed: 918)
        let user = game.openings[1]
        try game.acceptJob(user)
        if game.market?.reserves == nil { game.market?.reserves = ReserveLists() }
        let club = (user + 1) % game.clubs.count
        let target = game.market?.phase == .season ? game.year - 1 : game.year
        game.market?.lastRosterSeason = FiledRosterSeason(year: target, complete: true,
                                                          playersByClub: [club: Set(game.clubs[club].players.map(\.id))])
        return (game, user)
    }

    private func withDefense(_ coverage: Coverage, club: Int, in game: Career) -> Career {
        var trial = game
        trial.clubs[club].plan.defense = coverage
        return trial
    }

    /// Pressure man prices a defensive back's speed and the other coverages his awareness, so the change in his
    /// projected grade between them shows which speed and awareness the club used.
    private func fitSwing(of player: Athlete, for club: Int, in game: Career) -> Double {
        withDefense(.press, club: club, in: game).evaluation(of: player, for: club).projectedGrade
            - withDefense(.quarters, club: club, in: game).evaluation(of: player, for: club).projectedGrade
    }

    func testTheClubKnowsItsOwnPlayersSkillsAndReadsAnUnfamiliarPlayerWithError() throws {
        let (game, user) = try newCareer()
        let state = game.random.state
        let club = (user + 1) % game.clubs.count
        let own = try XCTUnwrap(game.clubs[club].players.first { game.wasOnRosterLastSeason($0.id, club: club) })
        XCTAssertEqual(game.staffSkills(of: own, for: club), own.skills)
        let market = try XCTUnwrap(game.market?.freeAgents.filter { !game.wasOnRosterLastSeason($0.id, club: club) })
        var differing = 0
        for player in market.prefix(40) {
            let read = game.staffSkills(of: player, for: club)
            XCTAssertEqual(read, game.staffSkills(of: player, for: club), "A read is stable")
            let report = game.proScoutingReport(for: player, observer: club)
            for key in [\Skills.power, \.speed, \.technique, \.awareness, \.hands, \.stamina] {
                XCTAssertLessThanOrEqual(abs(read[keyPath: key] - player.skills[keyPath: key]), report.skillMargin + 1e-9)
            }
            if read != player.skills { differing += 1 }
        }
        XCTAssertGreaterThan(differing, 30)
        XCTAssertEqual(game.random.state, state, "Reading skills never draws from the career stream")
    }

    func testValuationFitUsesTheSkillReadInsteadOfTrueSkills() throws {
        let (game, user) = try newCareer()
        let club = game.clubs[(user + 1) % game.clubs.count]
        let read = Skills(power: 60, speed: 52, technique: 64, awareness: 81, hands: 55, stamina: 70)
        var checked = 0
        for position in [Position.wr, .te, .cb, .s, .lb, .og, .rb, .dt, .k] {
            let player = try XCTUnwrap(game.market?.freeAgents.first { $0.position == position }
                                           ?? game.clubs.lazy.flatMap(\.players).first { $0.position == position })
            var different = player
            different.skills = Skills(power: 90, speed: 95, technique: 40, awareness: 45, hands: 90, stamina: 40)
            for offense in Attack.allCases {
                for coverage in Coverage.allCases {
                    var team = club
                    team.plan.offense = offense
                    team.plan.defense = coverage
                    let first = Evaluation.value(player, to: team, line: nil, cap: LeagueMarket.standardCap, assessedGrade: 70, skillRead: read)
                    let second = Evaluation.value(different, to: team, line: nil, cap: LeagueMarket.standardCap, assessedGrade: 70, skillRead: read)
                    XCTAssertEqual(first.projectedGrade, second.projectedGrade, accuracy: 1e-9, "\(position) \(offense) \(coverage)")
                    XCTAssertEqual(first.estimate, second.estimate)
                    checked += 1
                }
            }
        }
        XCTAssertEqual(checked, 9 * Attack.allCases.count * Coverage.allCases.count)
    }

    func testClubPricesAnUnfamiliarDefensiveBackByItsReadAndItsOwnByWhatItKnows() throws {
        let (game, user) = try newCareer()
        let club = (user + 1) % game.clubs.count
        let defensiveBacks: [Position] = [.cb, .s, .lb]
        let unfamiliar = try XCTUnwrap(game.market?.freeAgents.first { player in
            guard defensiveBacks.contains(player.position), !game.wasOnRosterLastSeason(player.id, club: club) else { return false }
            let read = game.staffSkills(of: player, for: club)
            return abs((read.speed - read.awareness) - (player.skills.speed - player.skills.awareness)) > 3
        })
        let read = game.staffSkills(of: unfamiliar, for: club)
        XCTAssertEqual(fitSwing(of: unfamiliar, for: club, in: game), (read.speed - read.awareness) * 0.11, accuracy: 1e-9)

        let own = try XCTUnwrap(game.clubs[club].players.first {
            defensiveBacks.contains($0.position) && game.wasOnRosterLastSeason($0.id, club: club)
        })
        XCTAssertEqual(fitSwing(of: own, for: club, in: game), (own.skills.speed - own.skills.awareness) * 0.11, accuracy: 1e-9)
    }

    func testRoleProjectionAndCampScoreIgnoreTrueSkillsOnceTheClubHasARead() throws {
        let (game, user) = try newCareer()
        let club = game.clubs[(user + 1) % game.clubs.count]
        let guardPlayer = try XCTUnwrap(club.players.first { $0.position == .og })
        let read = Skills(power: 58, speed: 77, technique: 66, awareness: 61, hands: 40, stamina: 70)
        // The same overall with a different true speed. The club's no-film overall read is unchanged.
        var different = guardPlayer
        different.skills.speed = guardPlayer.skills.speed > 70 ? 35 : 95
        XCTAssertEqual(different.grade, guardPlayer.grade)
        for role in PlayerRole.options(at: .og) {
            XCTAssertEqual(role.estimate(guardPlayer, baseline: 70, read: read), role.estimate(different, baseline: 70, read: read))
        }
        XCTAssertEqual(CampDepth.score(guardPlayer, club: club, film: nil, read: read),
                       CampDepth.score(different, club: club, film: nil, read: read), accuracy: 1e-9)
    }

    func testRivalOpeningDepthStartsThePlayerTheClubReadsAsTheBetterFit() throws {
        let game = Career(seed: 27)
        var club = game.clubs[0]
        let evaluator = game.staffMember(.scouting, club: 0)
        let quality = (evaluator?.evaluation ?? 65) + (evaluator?.specialty == .qb ? 8 : 0)
        let role = PlayerRole.preferred(at: .qb, in: club.plan)
        var p = club.depth(at: .qb)[0]
        p.weeksOut = 0
        // Two copies of the same passer. The club reads both overalls exactly, but reads one as the worse fit
        // for its role and the other as the better fit.
        var worse: Athlete?, better: Athlete?
        for id in 50_000..<53_000 where worse == nil || better == nil {
            p.id = id
            guard Evaluation.grade(p, observer: 0, evidence: 0, scoutQuality: quality) == p.grade else { continue }
            let read = game.staffRoleEstimate(role, for: p, baseline: p.grade, observer: 0)
            let truth = role.estimate(p, baseline: p.grade)
            if read < truth && worse == nil { worse = p }
            if read > truth && better == nil { better = p }
        }
        let first = try XCTUnwrap(worse), second = try XCTUnwrap(better)
        club.players = [first, second]
        _ = game.setRivalOpeningDepth(&club, previousSeason: [:])
        XCTAssertEqual(club.players.map(\.id), [second.id, first.id])
    }

    func testCampRecruitingGradeUsesTheClubsEvidenceRead() throws {
        let (game, user) = try newCareer()
        let id = (user + 1) % game.clubs.count
        let club = game.clubs[id]
        let ledger = try XCTUnwrap(game.market)
        let own = try XCTUnwrap(club.players.first { player in
            game.wasOnRosterLastSeason(player.id, club: id) && [.og, .ot, .c].contains(player.position) &&
                CampDepth.score(player, club: club, film: nil) != CampDepth.score(player, club: club, film: nil, read: player.skills)
        })
        let expected = CampDepth.recruitingGrade(own, for: club, camp: game.preseasonStatistics?[own.id],
                                                 lastSeason: ledger.lastSeason[own.id], read: own.skills, assessment: own.grade)
            + game.campReturnMerit(own, for: club, ledger: ledger)
        XCTAssertEqual(game.campRecruitingGrade(own, for: club, ledger: ledger), expected, accuracy: 1e-9)
    }

    func testCardNoteFollowsTheStaffsReadOfSpeedAndPower() throws {
        let (game, user) = try newCareer()
        let linemen: [Position] = [.ot, .og, .c]
        // A lineman the GM's staff reads by scouting: a free agent, or another club's player when no free agent fits.
        let pool = (game.market?.freeAgents ?? []) + game.clubs.indices.filter { $0 != user }.flatMap { game.clubs[$0].players }
        let player = try XCTUnwrap(pool.first { player in
            guard linemen.contains(player.position), !game.wasOnRosterLastSeason(player.id, club: user) else { return false }
            let read = game.staffSkills(of: player, for: user)
            return (read.speed > read.power) != (player.skills.speed > player.skills.power)
        })
        let read = game.staffSkills(of: player, for: user)
        XCTAssertEqual(game.matchupStyleNote(for: player, observer: user),
                       read.speed > read.power ? "Wins more often with movement than power." : "Leans on strength in individual matchups.")
    }

    func testOlderSaveWithoutAStoredRankPlacesAnInjuredPlayerByTheClubsRead() throws {
        let (game, user) = try newCareer()
        var found: (career: Career, club: Int, player: Athlete, rank: Int)?
        search: for club in game.clubs.indices where club != user {
            for position in Position.allCases {
                let depth = game.clubs[club].depth(at: position)
                guard depth.count >= 3 else { continue }
                for player in depth {
                    let rest = depth.filter { $0.id != player.id }
                    // The club knows its own players (#239); the example is one a read with no film would misplace.
                    let read = game.staffGrade(of: player, for: club)
                    XCTAssertEqual(read, player.grade)
                    let byRead = rest.filter { game.staffGrade(of: $0, for: club) >= read }.count
                    let blind = rest.filter { Evaluation.grade($0, observer: club) >= Evaluation.grade(player, observer: club) }.count
                    guard byRead != blind else { continue }
                    var trial = game
                    trial.clubs[club].players.removeAll { $0.id == player.id }
                    // An older save stored the injured player without his rank.
                    trial.market?.reserves?.injured[club] = [player]
                    trial.market?.reserves?.depthBeforeInjury = nil
                    trial.market?.reserves?.peersAheadOnReturn = nil
                    found = (trial, club, player, byRead)
                    break search
                }
            }
        }
        let (career, club, player, rank) = try XCTUnwrap(found)
        let projection = career.clubs[club].includingInjuredReserve(career.market?.reserves) { career.staffGrade(of: $0, for: club) }
        XCTAssertEqual(projection.depth(at: player.position).firstIndex { $0.id == player.id }, rank)
    }
}
