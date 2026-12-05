import XCTest
@testable import PersonnelCore

final class SplitRoleDevelopmentTests: XCTestCase {
    func testRoleWorkFollowsActualClubRepsAcrossAChangeOfEmployer() throws {
        let game = Career(seed: 83751)
        let early = game.clubs[13], late = game.clubs[25]
        let player = try XCTUnwrap(early.depth(at: .lb).first)
        var start = player
        start.age = 30
        // Room below his ceiling, so each club's work shows rather than being lost to it (#251).
        start.ceiling = Skills(power: 99, speed: 99, technique: 99, awareness: 99, hands: 99, stamina: 99)
        var work = PlayerLine()
        work.snaps = 600
        work.specialSnaps = 33
        var film = FilmCounts()
        film.coverageReads = 90
        work.film = film
        var coverageUnit = PlayerLine()
        coverageUnit.snaps = 74
        coverageUnit.specialSnaps = 74
        var total = work
        total.add(coverageUnit)
        var coveragePlan = early.plan, runPlan = late.plan
        coveragePlan.defense = .quarters
        coveragePlan.nickelRate = 0.7
        runPlan.nickelRate = 0.3
        XCTAssertNotEqual(PlayerRole.preferred(at: .lb, in: coveragePlan).name, PlayerRole.preferred(at: .lb, in: runPlan).name)
        let first = ClubInstruction(club: early.id, coach: nil, plan: coveragePlan)
        let next = ClubInstruction(club: late.id, coach: nil, plan: runPlan)
        let both = PlayerInstruction(terms: [.init(staff: first, weeks: 8), .init(staff: next, weeks: 10)], earlierWeeks: 0)
        let onlyFirst = PlayerInstruction(terms: [.init(staff: first, weeks: 18)], earlierWeeks: 0)
        let lines = [early.id: work, late.id: coverageUnit]
        func train(_ local: PlayerLine, _ splits: [Int: PlayerLine]?, _ instruction: PlayerInstruction) -> Athlete {
            var p = start, random = RandomSource(seed: 437)
            DevelopmentWork.train(&p, season: total, local: local, plan: late.plan, coach: nil, instruction: instruction,
                                  shareAway: 0, recovering: false, clubLines: splits, random: &random)
            return p
        }
        let completed = train(coverageUnit, lines, both)
        XCTAssertEqual(completed.skills, train(work, lines, both).skills)
        XCTAssertEqual(completed.skills, train(work, nil, onlyFirst).skills)
        XCTAssertGreaterThan(completed.skills.awareness, train(coverageUnit, nil, both).skills.awareness)
        var half = work
        half.snaps = 300
        half.specialSnaps = 16
        half.film?.coverageReads = 45
        let onlyNext = PlayerInstruction(terms: [.init(staff: next, weeks: 18)], earlierWeeks: 0)
        let lateWork = train(work, nil, onlyNext)
        let divided = train(half, [early.id: half, late.id: half], both)
        XCTAssertNotEqual(lateWork.skills.technique, completed.skills.technique)
        XCTAssertEqual(divided.skills.technique, (lateWork.skills.technique + completed.skills.technique) / 2, accuracy: 0.000001)
        let incomplete = PlayerInstruction(terms: both.terms, earlierWeeks: 7)
        XCTAssertEqual(train(coverageUnit, lines, incomplete).skills, train(coverageUnit, nil, incomplete).skills)
        let single = PlayerSeason(year: 2027, club: early.id, line: work)
        XCTAssertNil(single.workByClub(in: 2027, hasTeamLines: false))
        XCTAssertNil(single.workByClub(in: 2028, hasTeamLines: true))
        XCTAssertEqual(single.workByClub(in: 2027, hasTeamLines: true), [early.id: work])
    }

    func testOnlyAnActualDatedSeasonReleaseIdentifiesTheDepartingEmployer() throws {
        var game = Career(seed: 83751)
        let club = try XCTUnwrap(game.openings.first)
        try game.acceptJob(club)
        var ledger = try XCTUnwrap(game.market)
        let p = try XCTUnwrap(ledger.freeAgents.first)
        let old = game.clubs[club], latest = game.clubs[(club + 1) % game.clubs.count]
        func release(_ team: GameClub, week: Int, phase: LeaguePhase = .season) -> LeagueTransaction {
            LeagueTransaction(phase: phase, week: week, summary: "\(team.name) released \(p.name).",
                              clubIDs: [team.id], playerIDs: [p.id])
        }
        ledger.transactionSeasons = [2027: [release(old, week: 2), release(latest, week: 22), release(old, week: 0, phase: .camp),
            LeagueTransaction(phase: .season, week: 22, summary: "\(old.name) expressed interest in \(p.name).",
                              clubIDs: [old.id], playerIDs: [p.id])]]
        XCTAssertEqual(ledger.releasingClubsForUnsignedPlayers(in: 2027, clubs: game.clubs), [p.id: latest.id])
        XCTAssertTrue(ledger.releasingClubsForUnsignedPlayers(in: 2026, clubs: game.clubs).isEmpty)
    }
}
