import XCTest
@testable import PersonnelCore

final class InGameInjuryTests: XCTestCase {
    func testContactChangesWhichActualParticipantIsExposed() {
        let club = Career(seed: 617).clubs[0]
        let qb = club.depth(at: .qb)[0], rb = club.depth(at: .rb)[0]
        let unit = [qb, rb] + Array(club.depth(at: .wr).prefix(3))
        var play = PlayEvent(id: 3, quarter: 1, seconds: 700, offenseID: club.id, down: 2, toGo: 5,
                             spot: 40, kind: .run, yards: 4)
        play.carrierID = rb.id
        func exposure(_ id: Int) -> Int {
            (0..<200).filter {
                InGameInjury.player(in: unit, offense: true, passer: qb.id, play: play, draw: Double($0) / 200).id == id
            }.count
        }
        let pocket = exposure(qb.id), carry = exposure(rb.id)
        XCTAssertGreaterThan(carry, pocket * 2)
        play.kind = .sack
        play.carrierID = nil
        XCTAssertGreaterThan(exposure(qb.id), pocket * 2)
        XCTAssertLessThan(exposure(rb.id), carry)
    }

    func testReadOptionSlideCarriesLessExposureThanFinishingThroughContact() throws {
        let league = Career(seed: 78340)
        var offense = league.clubs[7]
        let defense = league.clubs[19]
        offense.plan.offense = .zone
        let id = offense.depth(at: .qb)[0].id
        let index = try XCTUnwrap(offense.players.firstIndex { $0.id == id })
        offense.players[index].skills.speed = 95
        var slide: Int?, hit: Int?
        for seed in 0..<36 where slide == nil || hit == nil {
            var game = try FootballGame(home: offense, away: defense, seed: UInt64(92011 + seed))
            for play in game.finish().events where play.carrierID == id && play.readOption?.kept == true {
                let players = play.offensiveUnit.compactMap { slot in offense.players.first { $0.id == slot } }
                let exposure = (0..<200).filter {
                    InGameInjury.player(in: players, offense: true, passer: id, play: play, draw: Double($0) / 200).id == id
                }.count
                if play.readOption?.slid == true { slide = exposure }
                if play.firstRunContact != nil { hit = exposure }
            }
        }
        XCTAssertLessThan(try XCTUnwrap(slide), try XCTUnwrap(hit))
    }

    func testSpecialistsAndLongRecoveriesAppearInGamesAndSubstitutesTakeTheNextKick() throws {
        var specialistExits: Set<Position> = [], replacements: Set<Position> = [], longest = 0
        func check(_ record: GameRecord, teams: [GameClub], seed: Int) throws {
            var withdrawn = Set<Int>()
            for event in record.events {
                XCTAssertTrue(withdrawn.isDisjoint(with: event.offensiveUnit + event.defensiveUnit))
                guard let id = event.injuredID else { continue }
                XCTAssertTrue(withdrawn.insert(id).inserted)
                longest = max(longest, event.recoveryWeeks ?? 0)
                guard let club = teams.first(where: { $0.players.contains { $0.id == id } }),
                      let position = club.players.first(where: { $0.id == id })?.position,
                      [.k, .p].contains(position) else { continue }
                // A punter already covering an injured kicker can leave on a kickoff, and vice versa.
                let role: Position = event.kind == .punt ? .p : .k
                let kicks: [PlayKind] = role == .p ? [.punt] : [.kickoff, .fieldGoal, .missedKick]
                XCTAssertTrue(kicks.contains(event.kind), "Specialist left on \(event.kind) in seed \(seed)")
                XCTAssertEqual(event.kind == .kickoff ? event.defensiveUnit.first : event.carrierID, id)
                specialistExits.insert(role)
                if let next = record.events.dropFirst(event.id + 1).first(where: {
                    kicks.contains($0.kind) && ($0.kind == .kickoff ? $0.offenseID != club.id : $0.offenseID == club.id)
                }) {
                    let kicker = try XCTUnwrap(next.kind == .kickoff ? next.defensiveUnit.first : next.carrierID)
                    XCTAssertNotEqual(kicker, id)
                    XCTAssertTrue(club.players.contains { $0.id == kicker })
                    replacements.insert(role)
                }
            }
        }
        // These filed openers include clubs that had another kick after their specialist left.
        for seed in [9230, 9232, 9241] {
            var career = Career(seed: UInt64(seed))
            try career.acceptJob(career.openings[0])
            let user = try XCTUnwrap(career.userClub)
            let fixture = try XCTUnwrap(career.schedule.first { $0.week == 1 && $0.includes(user) })
            try career.advanceWeek()
            let record = try XCTUnwrap(career.latestGame)
            let filed = try XCTUnwrap(career.archivedGame(for: fixture))
            XCTAssertEqual(filed.homePoints, record.homePoints)
            XCTAssertEqual(filed.awayPoints, record.awayPoints)
            try check(record, teams: [career.clubs[fixture.home], career.clubs[fixture.away]], seed: seed)
        }
        let clubs = Array(Career(seed: 39).clubs.prefix(2))
        for seed in 1...240 {
            var match = try FootballGame(home: clubs[0], away: clubs[1], seed: UInt64(seed))
            try check(match.finish(), teams: clubs, seed: seed)
        }
        XCTAssertEqual(specialistExits, [.k, .p])
        XCTAssertEqual(replacements, [.k, .p])
        XCTAssertGreaterThan(longest, 35)
    }

    func testLongRecoveryFollowsTheSameSpringClockUsedForOffers() throws {
        var career = Career(seed: 220)
        let user = career.openings[0]
        try career.acceptJob(user)
        career.week = 23
        career.history = [SeasonFinish(year: career.year, champion: 1, runnerUp: 2,
                                       standings: Standings.table(career.schedule))]
        career.market?.phase = .review
        let id = career.clubs[user].depth(at: .qb)[0].id
        let index = try XCTUnwrap(career.clubs[user].players.firstIndex { $0.id == id })
        career.clubs[user].players[index].weeksOut = 36
        career.market?.contracts[id] = try Deal(annual: 1_000, years: 3, guaranteed: 1_500, shape: .even)
        let follow = MedicalFollowUp(position: .qb, otherStarters: [], adjustment: 0)
        career.injuriesByPlayer = [id: [.init(year: career.year, week: 22, club: user, expectedWeeks: 36,
                                             preseason: false, followUp: follow)]]
        func check(_ weeks: Int, _ beforeOpening: Int) throws {
            let active = career.clubs[user].players.first { $0.id == id }
            let injured = career.market?.reserves?.injured[user]?.first { $0.id == id }
            if career.userClub == user { XCTAssertNotNil(active, "The GM kept this player on his active roster.") }
            let p = try XCTUnwrap(active ?? injured, "The club still has this player at \(career.calendarPeriod).")
            XCTAssertEqual(p.weeksOut, weeks)
            let phase = try XCTUnwrap(career.market?.phase)
            XCTAssertEqual(MedicalCalendar.beforeContract(phase: phase, week: career.week,
                                                         played: career.campGamesPlayed, offset: 0), beforeOpening)
        }
        try check(36, 30)
        try career.openRetention()
        try check(31, 25)
        if career.userClub == nil { try career.acceptJob(career.openings[0]) }
        try career.openFreeAgency()
        try career.beginDraft()
        try check(25, 19)
        while career.market?.phase == .draft {
            let prospect = try XCTUnwrap(career.draft?.board.first { $0.teamID == nil })
            try career.chooseProspect(prospect.id)
        }
        try check(9, 3)
        let data = try PropertyListEncoder().encode(career)
        career = try PropertyListDecoder().decode(Career.self, from: data)
        let gm = try XCTUnwrap(career.userClub)
        if gm == user { try career.setCampProtection(id, keep: true) }
        try career.completeCampRoster(for: gm)
        try career.startNextSeason()
        try check(6, 0)
        XCTAssertEqual(career.injuriesByPlayer?[id]?.last?.followUp?.elapsed, 30)
    }

    func testInjuryKindsGiveManyOneGameAbsencesAndALongTail() {
        var missed: [Int: Int] = [:], zero = 0, total = 0
        var draws = RandomSource(seed: 332)
        for _ in 0..<20_000 {
            let weeks = InGameInjury.weeks(kind: draws.unit(), length: draws.unit(), rounding: draws.unit(),
                                           treatment: 0.65, age: 26)
            total += 1
            if weeks == 0 { zero += 1 } else { missed[min(weeks, 8), default: 0] += 1 }
        }
        let spells = Double(total - zero)
        func share(_ weeks: Int) -> Double { Double(missed[weeks] ?? 0) / spells }
        // One game is the most common absence, and eight or more is the next largest group.
        XCTAssertEqual((1...8).max { share($0) < share($1) }, 1)
        XCTAssertGreaterThan(share(8), share(2))
        // Every length in between still happens: no hole at seven weeks.
        for weeks in 2...7 { XCTAssertGreaterThan(share(weeks), 0.015, "\(weeks) weeks") }
        XCTAssertGreaterThan(Double(zero) / Double(total), 0.15)
        // Practice injuries are only recorded when they cost a game.
        var practice = RandomSource(seed: 333)
        for _ in 0..<2_000 {
            XCTAssertGreaterThan(InGameInjury.weeks(kind: practice.unit(), length: practice.unit(), rounding: practice.unit(),
                                                    treatment: 0.9, age: 24, practice: true), 0)
        }
    }

    func testTacklersAndTiredPlayersCarryMoreRiskThanPlayersAwayFromTheBall() throws {
        let league = Career(seed: 617)
        let offense = league.clubs[0], defense = league.clubs[1]
        let qb = offense.depth(at: .qb)[0], rb = offense.depth(at: .rb)[0]
        let attack = [qb, rb] + Array(offense.depth(at: .wr).prefix(3))
        let lb = defense.depth(at: .lb)[0], corner = defense.depth(at: .cb)[0]
        var play = PlayEvent(id: 9, quarter: 2, seconds: 500, offenseID: offense.id, down: 1, toGo: 10,
                             spot: 30, kind: .run, yards: 6)
        play.carrierID = rb.id
        play.tackle = TackleCredit(playerID: lb.id)
        func risk(_ id: Int, wear: [Int: Double] = [:]) throws -> Double {
            try XCTUnwrap(InGameInjury.exposures(offense: attack, defense: [lb, corner], passer: qb.id, play: play, wear: wear)
                .first { $0.player.id == id }).risk
        }
        XCTAssertGreaterThan(try risk(lb.id), try risk(corner.id) * 3)
        XCTAssertGreaterThan(try risk(rb.id), try risk(qb.id) * 3)
        XCTAssertGreaterThan(try risk(corner.id, wear: [corner.id: 1]), try risk(corner.id) * 1.3)
    }

    func testReturnedKicksExposeBothUnits() throws {
        let league = Career(seed: 618)
        let kicking = Array(league.clubs[2].players.prefix(11)), receiving = Array(league.clubs[3].players.prefix(11))
        var kick = PlayEvent(id: 4, quarter: 1, seconds: 900, offenseID: league.clubs[3].id, down: 1, toGo: 10,
                             spot: 25, kind: .kickoff, yards: 0)
        func total(_ play: PlayEvent) -> Double {
            InGameInjury.kickExposures(kicking: kicking, receiving: receiving, play: play, specialist: kicking[0].id, wear: [:])
                .reduce(0) { $0 + $1.risk }
        }
        let touchback = total(kick)
        kick.returnerID = receiving[0].id
        kick.returnYards = 31
        XCTAssertGreaterThan(total(kick), touchback * 2.5)
        let exposures = InGameInjury.kickExposures(kicking: kicking, receiving: receiving, play: kick,
                                                   specialist: kicking[0].id, wear: [:])
        XCTAssertEqual(exposures.first { $0.player.id == kicking[0].id }?.risk, 0)
        XCTAssertTrue(exposures.filter { $0.player.id != kicking[0].id && ![.k, .p].contains($0.player.position) }.allSatisfy { $0.risk > 0 })
    }

    func testPracticeInjuriesUseTheirOwnStreamAndSaveAsPractice() throws {
        var career = Career(seed: 619)
        try career.acceptJob(career.openings[0])
        let before = career.random
        var hurt: [Int: Int] = [:]
        for club in career.clubs.indices { hurt.merge(career.practiceWeek(for: club, intensity: 1, camp: false)) { $1 } }
        XCTAssertEqual(career.random, before)
        XCTAssertFalse(hurt.isEmpty)
        for (id, weeks) in hurt {
            let player = try XCTUnwrap(career.clubs.flatMap(\.players).first { $0.id == id })
            XCTAssertEqual(player.weeksOut, weeks)
            XCTAssertEqual(career.injuriesByPlayer?[id]?.last?.practice, true)
            XCTAssertEqual(career.injuriesByPlayer?[id]?.last?.expectedWeeks, weeks)
        }
        // A record saved before practice injuries existed still loads, with no practice flag.
        let old = Data(#"{"year":2026,"week":3,"club":4,"expectedWeeks":2,"preseason":false}"#.utf8)
        XCTAssertNil(try JSONDecoder().decode(InjuryRecord.self, from: old).practice)
    }
}
