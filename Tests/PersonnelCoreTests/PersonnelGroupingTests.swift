import XCTest
@testable import PersonnelCore

final class PersonnelGroupingTests: XCTestCase {
    func testEarlyDownNickelRespondsToTheActualAvailableReceivers() throws {
        let clubs = Career(seed: 64511).clubs
        var offense = try AvailableRoster(clubs[0])
        var plan = clubs[1].plan
        plan.nickelRate = 0.6
        plan.adaptation = 0.40
        plan.defensiveAdaptation = 0.75
        func rate(_ unit: [Athlete], quarter: Int = 1, seconds: Int = 760, margin: Int = 0,
                  down: Int = 1, distance: Int = 10, spot: Int = 32) -> Double {
            plan.nickelRate(against: unit, quarter: quarter, seconds: seconds, margin: margin, down: down, distance: distance, spot: spot)
        }
        let ends = offense.offensiveUnit(twoEnds: true, wear: [:])
        let wide = offense.offensiveUnit(twoEnds: false, wear: [:])
        XCTAssertLessThan(rate(ends), 0.6)
        XCTAssertGreaterThan(rate(wide), 0.6)
        XCTAssertGreaterThan(rate(ends), 0)
        XCTAssertLessThan(rate(wide), 1)
        let adaptiveWide = rate(wide), adaptiveEnds = rate(ends)
        plan.defensiveAdaptation = 0
        XCTAssertLessThan(rate(wide), adaptiveWide)
        XCTAssertGreaterThan(rate(ends), adaptiveEnds)
        let initialWide = rate(wide), initialEnds = rate(ends)
        plan.adaptation = 1
        XCTAssertEqual(rate(wide), initialWide)
        XCTAssertEqual(rate(ends), initialEnds)
        for player in clubs[0].depth(at: .te).dropFirst() { XCTAssertTrue(offense.withdraw(player)) }
        let replacement = offense.offensiveUnit(twoEnds: true, wear: [:])
        XCTAssertEqual(replacement[10].position, .wr)
        XCTAssertEqual(rate(replacement), rate(wide))
        XCTAssertEqual(Set(replacement.map(\.id)).count, 11)
        XCTAssertEqual(rate(wide, quarter: 4), initialWide)
        XCTAssertEqual(rate(ends, margin: 14), initialEnds)
        XCTAssertGreaterThan(rate(wide, down: 3), rate(ends, down: 3))
        XCTAssertGreaterThan(rate(ends, down: 3), initialEnds)
        XCTAssertGreaterThan(rate(wide, quarter: 2, seconds: 120), initialWide)
        XCTAssertEqual(rate(wide, quarter: 4, seconds: 90, margin: 14), initialWide)
        XCTAssertLessThan(rate(wide, spot: 96), initialWide)
        XCTAssertLessThan(rate(ends, spot: 96), initialEnds)
    }

    func testTwoTightEndsOnThirdAndLongDrawMostlySubPackages() throws {
        let clubs = Career(seed: 64511).clubs
        var offense = try AvailableRoster(clubs[0])
        let ends = offense.offensiveUnit(twoEnds: true, wear: [:])
        let wide = offense.offensiveUnit(twoEnds: false, wear: [:])
        for adaptation in [0.0, 0.5, 1.0] {
            var plan = clubs[1].plan
            plan.nickelRate = 0.53
            plan.defensiveAdaptation = adaptation
            func rate(_ unit: [Athlete], down: Int, distance: Int) -> Double {
                plan.nickelRate(against: unit, quarter: 1, seconds: 760, margin: 0, down: down, distance: distance, spot: 40)
            }
            for distance in [4, 7, 12] {
                let heavy = rate(ends, down: 3, distance: distance), spread = rate(wide, down: 3, distance: distance)
                // Most of the way to the three-receiver answer, but the heavier personnel keeps more base snaps.
                XCTAssertGreaterThan(heavy, (rate(ends, down: 1, distance: 10) + spread) / 2)
                XCTAssertGreaterThan(heavy, 0.75)
                XCTAssertLessThan(heavy, spread)
            }
            // Short yardage still matches the run threat.
            XCTAssertLessThan(rate(ends, down: 3, distance: 2), plan.baseNickelRate)
            XCTAssertEqual(rate(ends, down: 2, distance: 6), rate(ends, down: 1, distance: 10))
        }
    }

    func testShortDistanceAwayFromTheGoalLineAndLongSecondDownsFollowTheDownNotJustThePersonnel() throws {
        let clubs = Career(seed: 64511).clubs
        var offense = try AvailableRoster(clubs[0])
        let ends = offense.offensiveUnit(twoEnds: true, wear: [:])
        let wide = offense.offensiveUnit(twoEnds: false, wear: [:])
        for adaptation in [0.0, 0.5, 1.0] {
            var plan = clubs[1].plan
            plan.nickelRate = 0.53
            plan.defensiveAdaptation = adaptation
            func rate(_ unit: [Athlete], down: Int = 1, distance: Int = 10, spot: Int = 40) -> Double {
                plan.nickelRate(against: unit, quarter: 1, seconds: 760, margin: 0, down: down, distance: distance, spot: spot)
            }
            // A short distance in the open field keeps the whole field to cover. Only the goal line compresses it.
            for unit in [ends, wide] {
                XCTAssertEqual(rate(unit, down: 2, distance: 1), rate(unit), accuracy: 1e-12)
                XCTAssertLessThan(rate(unit, down: 1, distance: 3, spot: 97), rate(unit))
            }
            XCTAssertEqual(rate(ends, down: 3, distance: 2), rate(ends), accuracy: 1e-12)
            // The long-down passing threat starts at seven yards and adds to the personnel match in full.
            XCTAssertEqual(rate(ends, down: 2, distance: 7) - rate(ends), 0.15, accuracy: 1e-12)
            XCTAssertEqual(rate(ends, down: 2, distance: 6), rate(ends), accuracy: 1e-12)
            XCTAssertGreaterThan(rate(wide, down: 2, distance: 7), rate(wide))
            // Third and three is a passing down against two tight ends.
            XCTAssertGreaterThan(rate(ends, down: 3, distance: 3), 0.75)
        }
    }

    func testDefensiveSubstitutionChangesWhoFacesThreeWideAndTwoTightEnds() throws {
        let clubs = Career(seed: 64511).clubs
        let positions = Dictionary(uniqueKeysWithValues: (clubs[0].players + clubs[1].players).map { ($0.id, $0.position) })
        var samples: [Int: (nickel: Int, total: Int)] = [:]
        for seed in 1...20 {
            var match = try FootballGame(home: clubs[0], away: clubs[1], seed: UInt64(seed))
            var scores: [Int: Int] = [:]
            for play in match.finish().events {
                defer {
                    for club in [clubs[0].id, clubs[1].id] { scores[club, default: 0] += play.points(for: club) }
                }
                guard play.quarter == 1, play.down == 1, play.spot < 80, play.toGo >= 3,
                      abs(scores[clubs[0].id, default: 0] - scores[clubs[1].id, default: 0]) <= 8,
                      play.offensiveUnit.count == 11, play.defensiveUnit.count == 11 else { continue }
                let wideouts = play.offensiveUnit.suffix(4).filter { positions[$0] == .wr }.count
                let defensiveBacks = play.defensiveUnit.filter { positions[$0] == .cb || positions[$0] == .s }.count
                samples[wideouts, default: (0, 0)].total += 1
                samples[wideouts, default: (0, 0)].nickel += defensiveBacks >= 5 ? 1 : 0
            }
        }
        let wide = try XCTUnwrap(samples[3]), ends = try XCTUnwrap(samples[2])
        XCTAssertGreaterThan(wide.total, 30)
        XCTAssertGreaterThan(ends.total, 25)
        XCTAssertGreaterThan(Double(wide.nickel) / Double(wide.total), Double(ends.nickel) / Double(ends.total) + 0.20)
    }

    func testSecondTightEndsTradeRoleMedicalCoverAndKickingDutyFollowTheStaff() throws {
        var career = Career(seed: 918)
        let club = career.openings[0], buyer = (club + 1) % 32
        try career.acceptJob(club)
        let depth = career.clubs[club].depth(at: .te)
        let starter = depth[0], second = depth[1], third = depth[2]
        let proposal = TradeProposal(id: 1, buyer: buyer, seller: club, offered: TradeAssets(),
                                     wanted: TradeAssets(players: [third.id]), year: career.year, week: 1)
        var injury = PlayEvent(id: 3, quarter: 2, seconds: 80, offenseID: club, down: 1, toGo: 10, spot: 35, kind: .run, yards: 1)
        injury.injuredID = second.id
        injury.recoveryWeeks = 3
        for attack in [Attack.protected, .spread] {
            var sample = career
            sample.clubs[club].plan.offense = attack
            let heavy = attack == .protected
            let room = try XCTUnwrap(sample.tradeImpact(proposal, for: club).first { $0.hasPrefix("TE after trade") })
            let first = sample.nameWithOverall(starter, observer: club), next = sample.nameWithOverall(second, observer: club)
            XCTAssertTrue(room.contains(heavy ? "\(first), \(next)." : "Next up · \(next)"), room)
            // The two tight ends are the strongest coverage prospects when they are reserves.
            var coverageClub = sample.clubs[club]
            for index in coverageClub.players.indices {
                let player = coverageClub.players[index]
                let ability = player.id == second.id ? 100.0 : (player.id == third.id ? 95.0 : 50.0)
                coverageClub.players[index].skills.speed = ability
                coverageClub.players[index].skills.technique = ability
                coverageClub.players[index].skills.awareness = ability
            }
            let available = try AvailableRoster(coverageClub)
            let kicker = available.specialist(.k)
            XCTAssertEqual(available.specialTeams(.kickoffCoverage, specialist: kicker).first { $0.position == .te }?.id, heavy ? third.id : second.id)
            sample.recordInjury(injury, home: club, away: buyer, preseason: false)
            XCTAssertEqual(sample.injuriesByPlayer?[second.id]?.last?.followUp?.otherStarters, heavy ? [starter.id] : nil)
            XCTAssertEqual(sample.clubs[club].players, career.clubs[club].players)
        }
    }

    func testRivalSeeksCoverForASecondStartingTightEndAndKeepsTheGMChartIntact() throws {
        var game = Career(seed: 684)
        let gm = game.openings[0], club = (gm + 1) % 32
        try game.acceptJob(gm)
        let original = game.clubs[gm].players
        let group = game.clubs[club].depth(at: .te)
        for p in group.dropFirst() {
            let index = try XCTUnwrap(game.clubs[club].players.firstIndex { $0.id == p.id })
            game.clubs[club].players[index].weeksOut = 4
        }
        let reserve = try XCTUnwrap(game.market?.freeAgents.first { $0.position == .te && $0.weeksOut == 0 })
        game.market?.freeAgents.removeAll { $0.id == reserve.id }
        var lists = game.market?.reserves ?? ReserveLists()
        lists.practice[club, default: []].append(reserve)
        game.market?.reserves = lists
        game.market?.contracts[reserve.id] = Deal(developmental: .practice, week: game.week)

        for attack in [Attack.spread, .protected] {
            var sample = game
            sample.clubs[club].plan.offense = attack
            _ = try sample.prepareRivalRosters()
            let moved = sample.market?.reserves?.injured[club]?.filter { $0.position == .te } ?? []
            // Both staffs can fund IR for the same long absences. Only the two-tight-end staff needs the promotion.
            XCTAssertEqual(Set(moved.map(\.id)), Set(group.dropFirst().map(\.id)))
            XCTAssertEqual(sample.clubs[club].players.contains { $0.id == reserve.id }, attack == .protected)
            XCTAssertEqual(sample.market?.reserves?.practice[club]?.contains { $0.id == reserve.id } == true, attack == .spread)
            XCTAssertEqual(sample.clubs[gm].players, original)
        }
    }

    func testMissingCentersAndCornersUseHealthyNeighborsAndPreserveTheChart() throws {
        var team = Career(seed: 11).clubs[1]
        let guards = team.depth(at: .og), safeties = team.depth(at: .s)
        team.move(guards[3].id, to: 2)
        for index in team.players.indices where [.c, .cb].contains(team.players[index].position) {
            team.players[index].weeksOut = 2
        }
        let chart = team.players
        var roster = try AvailableRoster(team)
        let offense: [Position] = [.qb,.rb,.ot,.og,.c,.og,.ot,.wr,.wr,.te,.te]
        let defense: [Position] = [.edge,.dt,.dt,.edge,.lb,.lb,.cb,.cb,.cb,.s,.s]
        let starters = roster.unit(offense, wear: [:])
        XCTAssertEqual(starters[0].id, team.depth(at: .qb)[0].id)
        XCTAssertEqual(starters[3].id, guards[0].id)
        XCTAssertEqual(starters[5].id, guards[1].id)
        XCTAssertEqual(starters[4].id, guards[3].id)
        let tired = roster.unit(offense, wear: [guards[3].id: 1])
        XCTAssertEqual(tired[4].id, guards[2].id)
        XCTAssertTrue(roster.withdraw(guards[3]))
        XCTAssertEqual(roster.unit(offense, wear: [:])[4].id, guards[2].id)

        let secondary = roster.unit(defense, wear: [:])
        XCTAssertEqual(secondary[9].id, safeties[0].id)
        XCTAssertEqual(secondary[10].id, safeties[1].id)
        XCTAssertEqual(secondary[6].id, safeties[2].id)
        XCTAssertEqual(secondary[7].id, safeties[3].id)
        XCTAssertEqual(secondary[8].position, .wr)
        for unit in [starters, tired, secondary] {
            XCTAssertEqual(Set(unit.map(\.id)).count, 11)
            XCTAssertTrue(unit.allSatisfy { $0.weeksOut == 0 })
        }
        XCTAssertEqual(roster.club.players, chart)
    }

    func testKickingDutiesAndExtremeShortagesKeepElevenDistinctHealthyPlayers() throws {
        var team = Career(seed: 30).clubs[0]
        let kicker = team.depth(at: .k)[0], punter = team.depth(at: .p)[0]
        for missing in [kicker, punter] {
            var roster = try AvailableRoster(team)
            XCTAssertEqual(roster.specialist(missing.position).id, missing.id)
            XCTAssertTrue(roster.withdraw(missing))
            let replacement = roster.specialist(missing.position)
            XCTAssertEqual(replacement.id, missing.id == kicker.id ? punter.id : kicker.id)
            let kicking = roster.specialTeams(missing.position == .k ? .kickoffCoverage : .puntCoverage, specialist: replacement)
            XCTAssertEqual(kicking.first?.id, replacement.id)
            XCTAssertEqual(Set(kicking.map(\.id)).count, 11)
            XCTAssertFalse(kicking.contains { $0.position == .qb || $0.id == missing.id })
        }

        // With no ordinary returners and both specialists lost, field players cover both duties.
        let out: [Position] = [.wr,.rb,.cb,.k,.p]
        for index in team.players.indices where out.contains(team.players[index].position) { team.players[index].weeksOut = 3 }
        let short = try AvailableRoster(team)
        XCTAssertNotEqual(short.returner(for: .kickoff).position, .qb)
        XCTAssertNotEqual(short.specialist(.k).position, .qb)
        XCTAssertEqual(Set(short.specialTeams(.kickoffReturn, specialist: short.returner(for: .kickoff)).map(\.id)).count, 11)
        XCTAssertFalse(short.handsTeam.contains { $0.position == .qb })

        // At the 11-player floor, an unrelated specialist may be the only player left.
        let last = Array(team.depth(at: .og)) + team.depth(at: .qb) + [kicker, punter] + team.depth(at: .c)
        team.players = last.map { player in var healthy = player; healthy.weeksOut = 0; return healthy }
        var exhausted = try AvailableRoster(team)
        XCTAssertFalse(exhausted.withdraw(kicker))
        let available = Set(team.players.map(\.id))
        let eleven = Array(repeating: Position.cb, count: 11)
        XCTAssertEqual(Set(exhausted.unit(eleven, wear: [:]).map(\.id)), available)
        XCTAssertEqual(Set(exhausted.specialTeams(.puntCoverage, specialist: punter).map(\.id)), available)
        XCTAssertEqual(Set(exhausted.handsTeam.map(\.id)), available)
        XCTAssertEqual(team.players, exhausted.club.players)
    }

    func testLegacySecondaryUsesItsOnFieldNickelRate() {
        for coverage in Coverage.allCases {
            var plan = StaffPlan(offense: .zone, defense: coverage)
            XCTAssertEqual(Position.cb.startingJobs(in: plan), coverage == .quarters ? 3 : 2)
            plan.nickelRate = 0.8
            XCTAssertEqual(Position.cb.startingJobs(in: plan), 3)
            plan.nickelRate = 0.4
            XCTAssertEqual(Position.cb.startingJobs(in: plan), 2)
        }
    }
}
