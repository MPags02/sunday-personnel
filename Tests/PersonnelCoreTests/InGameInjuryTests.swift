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
            let p = try XCTUnwrap(career.clubs[user].players.first { $0.id == id })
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
}
