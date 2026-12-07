import XCTest
@testable import PersonnelCore

final class InSeasonDevelopmentTests: XCTestCase {
    func testCheckpointGrowthComesFromSnapsAndAgingFadesLate() throws {
        let game = Career(seed: 812)
        var player = try XCTUnwrap(game.clubs[0].depth(at: .og).first)
        player.age = 23
        player.skills = Skills(power: 68, speed: 60, technique: 66, awareness: 62, hands: 40, stamina: 70)
        player.ceiling = Skills(power: 84, speed: 70, technique: 82, awareness: 80, hands: 50, stamina: 84)
        var starter = PlayerLine()
        starter.snaps = 520
        let plan = game.clubs[0].plan
        let played = InSeasonDevelopment.change(for: player, line: starter, week: 8, plan: plan, coach: nil, mentor: 0)
        let sat = InSeasonDevelopment.change(for: player, line: PlayerLine(), week: 8, plan: plan, coach: nil, mentor: 0)
        XCTAssertGreaterThan(played.grade(at: .og), sat.grade(at: .og), "Snaps drive in-season growth.")
        XCTAssertGreaterThanOrEqual(sat.grade(at: .og), 0)
        XCTAssertEqual(InSeasonDevelopment.change(for: player, line: starter, week: 7, plan: plan, coach: nil, mentor: 0), .zero,
                       "Only checkpoint weeks change ratings.")
        // A big statistical game is not an input: the same snaps give the same change.
        var productive = starter
        productive.rushes = 30
        productive.rushYards = 240
        XCTAssertEqual(InSeasonDevelopment.change(for: player, line: productive, week: 8, plan: plan, coach: nil, mentor: 0), played)
        // The ceiling stays a hard cap.
        var capped = player
        capped.skills = capped.ceiling!
        let atCeiling = InSeasonDevelopment.change(for: capped, line: starter, week: 8, plan: plan, coach: nil, mentor: 0)
        for skill in PersonnelSkill.allSkills { XCTAssertLessThanOrEqual(atCeiling[keyPath: skill.key], 0) }
        // A veteran past his position's onset fades a little late in the year, never early.
        // He has an ordinary aging profile (#251), so his position's norm shows.
        var veteran = try XCTUnwrap(game.clubs.flatMap(\.players).first {
            $0.position == .og && Aging.onsetShift(longevity: Aging.longevity(of: $0)) == 0
        })
        veteran.ceiling = player.ceiling
        veteran.age = 33
        veteran.skills = veteran.ceiling!
        XCTAssertEqual(InSeasonDevelopment.change(for: veteran, line: starter, week: 8, plan: plan, coach: nil, mentor: 0).speed, 0)
        let late = InSeasonDevelopment.change(for: veteran, line: starter, week: 16, plan: plan, coach: nil, mentor: 0)
        XCTAssertLessThan(late.speed, 0)
        XCTAssertGreaterThan(late.speed, -1, "The fade is small; most aging stays in the offseason.")
    }

    /// The late-season fade follows the player's own aging profile (#251), so a late ager does not wear down
    /// in the season and recover when the offseason opens.
    func testLateSeasonFadeFollowsThePlayersOwnAging() throws {
        let game = Career(seed: 813)
        let backs = game.clubs.flatMap(\.players).filter { $0.position == .rb }
        let shift = { (p: Athlete) in Aging.onsetShift(longevity: Aging.longevity(of: p)) }
        var late = try XCTUnwrap(backs.first { shift($0) >= 3 })
        var early = try XCTUnwrap(backs.first { shift($0) <= 0 })
        // One year past the position's usual onset: the usual back is aging, the late ager is not yet.
        for index in [0, 1] {
            var player = index == 0 ? late : early
            player.age = Aging.profile(.rb).onset
            player.skills = Skills(power: 80, speed: 85, technique: 75, awareness: 75, hands: 70, stamina: 82)
            player.ceiling = player.skills
            if index == 0 { late = player } else { early = player }
        }
        var starter = PlayerLine()
        starter.snaps = 800
        let plan = game.clubs[0].plan
        let lateFade = InSeasonDevelopment.change(for: late, line: starter, week: 16, plan: plan, coach: nil, mentor: 0)
        let earlyFade = InSeasonDevelopment.change(for: early, line: starter, week: 16, plan: plan, coach: nil, mentor: 0)
        XCTAssertLessThan(earlyFade.speed, 0)
        XCTAssertEqual(lateFade.speed, 0, "A late ager has not started to age, in the season or the offseason.")
        XCTAssertEqual(Aging.expectedLoss(age: late.age + 1, position: .rb, longevity: Aging.longevity(of: late)), 0)

        let shortCalendar = InSeasonDevelopment.checkpoints(for: 8)
        XCTAssertEqual(shortCalendar, [2, 4, 5, 7])
        let beforeFade = InSeasonDevelopment.change(for: early, line: starter, week: 4, plan: plan, coach: nil,
                                                     mentor: 0, checkpointWeeks: shortCalendar)
        let shortEarlyFade = InSeasonDevelopment.change(for: early, line: starter, week: 5, plan: plan, coach: nil,
                                                         mentor: 0, checkpointWeeks: shortCalendar)
        let shortLateFade = InSeasonDevelopment.change(for: late, line: starter, week: 5, plan: plan, coach: nil,
                                                        mentor: 0, checkpointWeeks: shortCalendar)
        XCTAssertEqual(beforeFade.speed, 0)
        XCTAssertLessThan(shortEarlyFade.speed, 0)
        XCTAssertEqual(shortLateFade.speed, 0)
    }

    func testSeasonPreviewsAreTakenBackSoTheYearMatchesASingleOffseasonPass() throws {
        var game = Career(seed: 26_404)
        let club = game.openings[0]
        try game.acceptJob(club)
        while !game.seasonEnded { try game.advanceWeek() }
        let gains = try XCTUnwrap(game.inSeasonGains)
        XCTAssertFalse(gains.isEmpty)
        let update = try XCTUnwrap(game.developmentUpdate)
        XCTAssertEqual(update.week, 16)
        XCTAssertEqual(update.club, club)
        let roster = Dictionary(uniqueKeysWithValues: game.clubs[club].players.map { ($0.id, $0) })
        for change in update.players {
            if let player = roster[change.playerID] { XCTAssertEqual(change.after, player.grade, "Own roster exact (#237).") }
            XCTAssertNotEqual(change.before, change.after)
            XCTAssertFalse(change.reason.contains("\u{2014}"))
        }
        // Players who play grow more in-season than players who sit, at the same young age.
        var starters: [Double] = [], idle: [Double] = []
        for team in game.clubs {
            for player in team.players where player.age <= 24 && ![.k, .p].contains(player.position) {
                let gain = gains[player.id]?.grade(at: player.position) ?? 0
                let snaps = (game.statistics[player.id]?.snaps ?? 0) - (game.statistics[player.id]?.specialSnaps ?? 0)
                if snaps >= 500 { starters.append(gain) } else if snaps == 0 { idle.append(gain) }
            }
        }
        XCTAssertFalse(starters.isEmpty)
        XCTAssertFalse(idle.isEmpty)
        XCTAssertGreaterThan(starters.reduce(0, +) / Double(starters.count), idle.reduce(0, +) / Double(idle.count))
        // Taking back the previews leaves the offseason exactly where a season without checkpoints would.
        var without = game
        for index in without.clubs.indices {
            Career.restoreSeasonStartSkills(&without.clubs[index].players, gains: gains)
        }
        if var market = without.market {
            Career.restoreSeasonStartSkills(&market.freeAgents, gains: gains)
            if var lists = market.reserves {
                for key in lists.practice.keys { Career.restoreSeasonStartSkills(&lists.practice[key]!, gains: gains) }
                for key in lists.injured.keys { Career.restoreSeasonStartSkills(&lists.injured[key]!, gains: gains) }
                var waived = lists.waivers.map(\.athlete)
                Career.restoreSeasonStartSkills(&waived, gains: gains)
                for index in lists.waivers.indices { lists.waivers[index].athlete = waived[index] }
                market.reserves = lists
            }
            without.market = market
        }
        without.inSeasonGains = nil
        without.developmentUpdate = nil
        try game.openRetention()
        try without.openRetention()
        for (a, b) in zip(game.clubs, without.clubs) {
            for (x, y) in zip(a.players, b.players) {
                XCTAssertEqual(x.id, y.id)
                for skill in PersonnelSkill.allSkills {
                    XCTAssertEqual(x.skills[keyPath: skill.key], y.skills[keyPath: skill.key], accuracy: 1e-6)
                }
            }
        }
        XCTAssertNil(game.inSeasonGains)
        XCTAssertNil(game.developmentUpdate)
    }
}
