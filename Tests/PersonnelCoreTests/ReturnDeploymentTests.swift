import XCTest
@testable import PersonnelCore

final class ReturnDeploymentTests: XCTestCase {
    private func skills(_ value: Double) -> Skills {
        Skills(power: value, speed: value, technique: value, awareness: value, hands: value, stamina: value)
    }

    private func footballTeam() -> (team: GameClub, star: Int, kick: Int, punt: Int) {
        var team = Career(seed: 38_081).clubs[0]
        for index in team.players.indices {
            team.players[index].skills = skills(48)
            team.players[index].weeksOut = 0
        }
        let backs = team.players.indices.filter { team.players[$0].position == .rb }
        let receivers = team.players.indices.filter { team.players[$0].position == .wr }
        team.players[backs[0]].skills = skills(99)
        team.players[backs[2]].skills = Skills(power: 94, speed: 96, technique: 60, awareness: 72, hands: 59, stamina: 80)
        team.players[receivers[3]].skills = Skills(power: 47, speed: 76, technique: 77, awareness: 91, hands: 96, stamina: 77)
        return (team, team.players[backs[0]].id, team.players[backs[2]].id, team.players[receivers[3]].id)
    }

    func testHealthyDepthCanSplitDutiesAndAnExceptionalStarterCanCover() throws {
        let fixture = footballTeam()
        var squad = try AvailableRoster(fixture.team)
        XCTAssertEqual(squad.returner(for: .kickoff).id, fixture.kick)
        XCTAssertEqual(squad.returner(for: .punt).id, fixture.punt)
        XCTAssertTrue(squad.withdraw(fixture.team.players.first { $0.id == fixture.kick }!))
        XCTAssertTrue(squad.withdraw(fixture.team.players.first { $0.id == fixture.punt }!))
        XCTAssertEqual(squad.returner(for: .kickoff).id, fixture.star)
        XCTAssertEqual(squad.returner(for: .punt).id, fixture.star)
        XCTAssertEqual(squad.club.depth(at: .rb).first?.id, fixture.star)
    }

    func testTwoDeepCoverageFieldsTheActualKickAndLosesItsPartnerWhenHeIsHurt() throws {
        let fixture = footballTeam()
        var team = fixture.team
        let corners = team.players.indices.filter { team.players[$0].position == .cb }
        team.players[corners[3]].skills = skills(99)
        let second = team.players[corners[3]]
        var squad = try AvailableRoster(team)
        let kicker = squad.specialist(.k)
        var fielders = Set<Int>()
        for seed in UInt64(1)...64 {
            let pair = squad.kickoffReceivers(wear: [:], kicker: kicker, seed: seed)
            fielders.insert(pair.fielding.id)
            let other = try XCTUnwrap(pair.partner)
            XCTAssertNotEqual(pair.fielding.id, other.id)
            let unit = squad.specialTeams(.kickoffReturn, specialist: pair.fielding, partner: other)
            XCTAssertEqual(unit.prefix(2).map(\.id), [pair.fielding.id, other.id])
            XCTAssertEqual(Set(unit.map(\.id)).count, 11)
        }
        XCTAssertEqual(fielders, Set([fixture.kick, second.id]))
        XCTAssertTrue(squad.withdraw(second))
        XCTAssertTrue(squad.withdraw(fixture.team.players.first { $0.id == fixture.punt }!))
        let pair = squad.kickoffReceivers(wear: [:], kicker: kicker, seed: 4)
        XCTAssertEqual(pair.fielding.id, fixture.kick)
        XCTAssertNil(pair.partner)
    }

    func testAnExceptionalFullTimeReceiverCanKeepPuntsWithACredibleKickoffPartner() throws {
        let fixture = footballTeam()
        var team = fixture.team
        for index in team.players.indices { team.players[index].skills = skills(46) }
        let receivers = team.players.indices.filter { team.players[$0].position == .wr }
        team.players[receivers[0]].skills = skills(99)
        team.players[receivers[3]].skills = skills(67)
        let starter = team.players[receivers[0]].id
        team.plan.scrimmageLoad = [starter: 1]
        let squad = try AvailableRoster(team)
        XCTAssertEqual(squad.returner(for: .punt).id, starter)
        XCTAssertEqual(squad.returner(for: .kickoff).id, team.players[receivers[3]].id)
    }

    func testACompressedPuntFavorsTheMoreReliableCatcher() throws {
        let fixture = footballTeam()
        var team = fixture.team
        let receivers = team.players.indices.filter { team.players[$0].position == .wr }
        team.players[receivers[3]].skills = Skills(power: 60, speed: 99, technique: 70, awareness: 65, hands: 73, stamina: 80)
        team.players[receivers[4]].skills = Skills(power: 60, speed: 60, technique: 80, awareness: 91, hands: 95, stamina: 80)
        let squad = try AvailableRoster(team)
        XCTAssertEqual(squad.returner(for: .punt).id, team.players[receivers[3]].id)
        XCTAssertEqual(squad.returner(for: .punt, nearGoal: true).id, team.players[receivers[4]].id)
    }

    func testWeeklyDeploymentUsesRecordedScrimmageWorkAndPreservesTheClubChart() throws {
        var career = Career(seed: 91_811)
        try career.acceptJob(career.openings[0])
        let club = try XCTUnwrap(career.userClub)
        for _ in 0..<6 { try career.advanceWeek() }
        let team = career.clubs[club]
        let opponent = career.clubs.first { $0.id != club }!.id
        let snaps = try XCTUnwrap(career.teamStatistics?[club])
        let load = try XCTUnwrap(career.weeklyPlan(for: club, against: opponent).team.plan.scrimmageLoad)
        let games = career.schedule.filter { $0.played && $0.includes(club) }.count
        XCTAssertGreaterThanOrEqual(games, 4)
        let starter = try XCTUnwrap(team.depth(at: .wr).first(where: { (snaps[$0.id]?.snaps ?? 0) > 40 }))
        let line = try XCTUnwrap(snaps[starter.id])
        let teams = line.specialSnaps ?? ((line.returnBreakdown?.kickoffs.attempts ?? 0) + (line.returnBreakdown?.punts.attempts ?? 0))
        let expected = min(1, Double(line.snaps - teams) / (45 * Double(games)))
        XCTAssertEqual(load[starter.id] ?? 0, expected, accuracy: 0.00001)
        XCTAssertNil(career.clubs[club].plan.scrimmageLoad)
    }

    func testUnclassifiedOldReturnsDoNotEraseScrimmageAssignments() throws {
        var career = Career(seed: 91_812)
        try career.acceptJob(career.openings[0])
        let club = try XCTUnwrap(career.userClub)
        let corner = try XCTUnwrap(career.clubs[club].depth(at: .cb).first)
        var line = PlayerLine()
        line.snaps = 540
        line.returns = 7
        line.takeaways = 7
        career.market?.lastSeason[corner.id] = line
        let rival = career.clubs.first { $0.id != club }!.id
        let plan = career.weeklyPlan(for: club, against: rival).team.plan
        XCTAssertEqual(plan.scrimmageLoad?[corner.id] ?? 0, 540.0 / (17 * 45), accuracy: 0.00001)
    }

    func testPrepareBothReturnDepthListsWithTheirOriginalEvidence() throws {
        var career = Career(seed: 91_812)
        try career.acceptJob(career.openings[0])
        let club = try XCTUnwrap(career.userClub)
        let kick = try XCTUnwrap(career.clubs[club].depth(at: .rb).first)
        let punt = try XCTUnwrap(career.clubs[club].depth(at: .wr).first)
        try career.setReturner(kick.id, for: .kickoff, club: club)
        try career.setReturner(punt.id, for: .punt, club: club)
        var old = PlayerLine()
        old.snaps = 210
        old.returns = 4
        let oldYear = career.year - 1
        career.playerHistory = [kick.id: [PlayerSeason(year: oldYear, club: club, line: old)]]

        for phase in [LeaguePhase.season, .camp] {
            career.market?.phase = phase
            let prepared = career.returnDepthCandidates(for: club, checkingCancellation: {})
            XCTAssertEqual(prepared[.kickoff]?.first?.id, kick.id)
            XCTAssertEqual(prepared[.punt]?.first?.id, punt.id)
            XCTAssertTrue(prepared[.kickoff]?.first?.evidence.contains("Return type uncharted") == true)
            for duty in ReturnDuty.allCases {
                let rows = try XCTUnwrap(prepared[duty])
                let single = career.returnDepthCandidates(duty, for: club)
                XCTAssertEqual(rows.map(\.player), single.map(\.player))
                XCTAssertEqual(rows.map(\.depth), single.map(\.depth))
                XCTAssertEqual(rows.map(\.evidence), single.map(\.evidence))
                XCTAssertEqual(rows.map(\.otherReturnEvidence), single.map(\.otherReturnEvidence))
                XCTAssertEqual(rows.map(\.workload), single.map(\.workload))
            }
        }
        var checks = 0
        XCTAssertThrowsError(try career.returnDepthCandidates(for: club, checkingCancellation: {
            checks += 1
            if checks == 3 { throw CancellationError() }
        })) { XCTAssertTrue($0 is CancellationError) }
        XCTAssertEqual(checks, 3)
    }

    func testActualReturnersReceiptsAndYardsSurviveGamebookReload() throws {
        let fixture = footballTeam()
        let opponent = Career(seed: 38_081).clubs[1]
        var sawKick = false, sawPunt = false
        // Every one of the first 16 games is checked, and more until the chosen returners have each fielded a kick.
        for seed in UInt64(1)...96 where seed <= 16 || !(sawKick && sawPunt) {
            var simulation = try FootballGame(home: fixture.team, away: opponent, seed: seed)
            let book = simulation.finish()
            let reopened = try JSONDecoder().decode(GameRecord.self, from: JSONEncoder().encode(book))
            var kick: [Int: [Int]] = [:], punt: [Int: [Int]] = [:]
            for event in reopened.events {
                guard let returner = event.returnerID, let yards = event.returnYards else { continue }
                if event.kind == .kickoff && event.offenseID == fixture.team.id {
                    XCTAssertEqual(event.offensiveUnit.first, returner)
                    sawKick = sawKick || returner == fixture.kick
                    kick[returner, default: []].append(yards)
                }
                if event.kind == .punt && event.offenseID == opponent.id {
                    XCTAssertEqual(event.defensiveUnit.first, returner)
                    sawPunt = sawPunt || returner == fixture.punt
                    punt[returner, default: []].append(yards)
                }
            }
            for id in Set(kick.keys).union(punt.keys) {
                let line = try XCTUnwrap(reopened.players[id]?.returnBreakdown)
                XCTAssertEqual(line.kickoffs.attempts, kick[id, default: []].count)
                XCTAssertEqual(line.kickoffs.yards, kick[id, default: []].reduce(0, +))
                XCTAssertEqual(line.punts.attempts, punt[id, default: []].count)
                XCTAssertEqual(line.punts.yards, punt[id, default: []].reduce(0, +))
            }
        }
        XCTAssertTrue(sawKick && sawPunt)
    }
}
