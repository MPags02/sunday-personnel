import XCTest
@testable import PersonnelCore

final class TrainingCampTests: XCTestCase {
    private func trainedSplit(_ player: Athlete, seed: UInt64, line: PlayerLine) -> (full: Athlete, beforeCamp: Athlete, work: CampWork, same: Bool) {
        var full = player, split = player
        var fullDraws = RandomSource(seed: seed), splitDraws = fullDraws
        DevelopmentWork.train(&full, season: line, local: line, plan: nil, coach: nil, shareAway: 0, recovering: false, random: &fullDraws)
        let work = CampWork.deferring(&split, year: 2030, random: &splitDraws) { player, preparation, aging, draws in
            DevelopmentWork.train(&player, season: line, local: line, plan: nil, coach: nil, shareAway: 0, recovering: false,
                                  preparationOverride: preparation, physicalAging: aging, random: &draws)
        }
        return (full, split, work, fullDraws == splitDraws)
    }

    func testCampAddsBackExactlyWhatTheOffseasonHeldBack() throws {
        let game = Career(seed: 812)
        let template = try XCTUnwrap(game.clubs[0].depth(at: .rb).first)
        var film = PlayerLine()
        film.snaps = 520
        film.rushes = 160
        film.targets = 30
        var vetSpeedLosses = 0, vetCount = 0
        for age in [22, 25, 29, 33] {
            for seed: UInt64 in 1...24 {
                var player = template
                player.age = age
                player.skills = Skills(power: 72, speed: 80, technique: 70, awareness: 68, hands: 66, stamina: 75)
                player.ceiling = age >= 29 ? player.skills : Skills(power: 85, speed: 88, technique: 84, awareness: 82, hands: 78, stamina: 86)
                let result = trainedSplit(player, seed: seed, line: film)
                XCTAssertTrue(result.same, "The split must leave the player's draws where the full year leaves them.")
                XCTAssertEqual(result.beforeCamp.ceiling, result.full.ceiling, "The ceiling ages once, when the offseason opens.")
                for skill in PersonnelSkill.allSkills {
                    XCTAssertEqual(result.beforeCamp.skills[keyPath: skill.key] + result.work.change[keyPath: skill.key],
                                   result.full.skills[keyPath: skill.key], accuracy: 1e-9, "Camp restores the full year at \(age).")
                }
                if age == 33 {
                    vetCount += 1
                    if result.work.change.speed < 0 { vetSpeedLosses += 1 }
                }
            }
        }
        XCTAssertGreaterThan(vetSpeedLosses, vetCount / 2, "A veteran past his position's onset loses his step in camp, not in the spring.")
    }

    func testRookieCampStepIsSeededAndCanSurpriseEitherWay() throws {
        let game = Career(seed: 812)
        let template = try XCTUnwrap(game.clubs[0].depth(at: .lb).first)
        var ups = 0, downs = 0
        for id in 0..<200 {
            var rookie = template
            rookie.id = 50_000 + id
            let change = CampStory.rookieChange(for: rookie, leagueSeed: 77, year: 2030)
            XCTAssertEqual(change, CampStory.rookieChange(for: rookie, leagueSeed: 77, year: 2030))
            let overall = change.grade(at: rookie.position)
            if overall >= 1 { ups += 1 }
            if overall <= -1 { downs += 1 }
            XCTAssertLessThan(abs(overall), 4)
        }
        XCTAssertGreaterThan(ups, 10, "Some rookies surprise in camp.")
        XCTAssertGreaterThan(downs, 10, "Some rookies struggle in camp.")
    }

    func testCampReasonNamesWhatHappened() throws {
        let game = Career(seed: 812)
        var veteran = try XCTUnwrap(game.clubs[0].depth(at: .cb).first)
        veteran.age = 32
        let slower = Skills(power: -0.6, speed: -2.4, technique: 0, awareness: 0, hands: 0, stamina: -0.8)
        XCTAssertEqual(CampStory.reason(for: veteran, change: slower, preparation: 0.4, rookie: false), "Lost a step at 32")
        veteran.age = 24
        let stronger = Skills(power: 0.4, speed: 0.2, technique: 2.1, awareness: 0.3, hands: 0, stamina: 0.5)
        XCTAssertEqual(CampStory.reason(for: veteran, change: stronger, preparation: 0.9, rookie: false), "Strong offseason, added coverage technique")
        let tired = Skills(power: 0, speed: -0.3, technique: -1.2, awareness: -0.2, hands: 0, stamina: -2.5)
        XCTAssertEqual(CampStory.reason(for: veteran, change: tired, preparation: 0.1, rookie: false), "Reported to camp out of shape")
        XCTAssertFalse(CampStory.reason(for: veteran, change: tired, preparation: 0.1, rookie: true).contains("\u{2014}"))
    }

    func testOffseasonHoldsBackCampWorkAndCampReportsTheGMsOwnPlayers() throws {
        // The GM must keep his job through the season review to run his own camp, so play careers, and each
        // career's openings, until one does.
        var kept: (game: Career, club: Int)?
        for seed in UInt64(26_404)...26_420 where kept == nil {
            for hired in Career(seed: seed).openings where kept == nil {
                var career = Career(seed: seed)
                try career.acceptJob(hired)
                while !career.seasonEnded { try career.advanceWeek() }
                try career.openRetention()
                if career.userClub == hired { kept = (career, hired) }
            }
        }
        let picked = try XCTUnwrap(kept)
        var game = picked.game
        let club = picked.club
        let held = try XCTUnwrap(game.campWork)
        XCTAssertFalse(held.isEmpty)
        XCTAssertTrue(held.values.allSatisfy { $0.year == game.year + 1 })
        // Saved careers keep the held-back work, and older saves without it still load.
        let saved = try JSONDecoder().decode(Career.self, from: JSONEncoder().encode(game))
        XCTAssertEqual(saved.campWork, game.campWork)
        try game.openFreeAgency()
        try game.beginDraft()
        var guardCount = 0
        while game.market?.phase == .draft, guardCount < 400 {
            guardCount += 1
            if let pick = game.draft?.onClock, pick.owner == club,
               let prospect = game.draft?.board.first(where: { $0.teamID == nil }) {
                try game.chooseProspect(prospect.id)
            } else {
                try game.advanceDraft()
            }
        }
        XCTAssertEqual(game.market?.phase, .camp)
        XCTAssertNil(game.campWork, "Camp applies every held-back change once.")
        let report = try XCTUnwrap(game.campReport)
        XCTAssertEqual(report.club, club)
        XCTAssertEqual(report.year, game.year + 1)
        XCTAssertFalse(report.players.isEmpty)
        let roster = Dictionary(uniqueKeysWithValues: game.clubs[club].players.map { ($0.id, $0) })
        for change in report.players {
            // Own roster exact (#237, #239): the report shows his true overall after camp.
            if let player = roster[change.playerID] { XCTAssertEqual(change.after, player.grade) }
            XCTAssertFalse(change.reason.isEmpty)
            XCTAssertFalse(change.reason.contains("\u{2014}"))
        }
        XCTAssertTrue(report.players.contains(where: \.rookie), "Drafted rookies take a first camp step.")
        XCTAssertTrue(report.aroundTheLeague.allSatisfy { roster[$0.playerID] == nil })
        XCTAssertLessThanOrEqual(report.aroundTheLeague.count, 12)
        // Most players move little; a few move 3 or more.
        let small = report.players.filter { abs($0.change) <= 2 }.count
        XCTAssertGreaterThan(small * 2, report.players.count)
        var again = game
        again.runTrainingCamp()
        XCTAssertEqual(again, game, "Camp runs once a year.")
    }

    func testOlderSaveAtCampHasNoHeldBackWork() throws {
        var game = Career(seed: 741)
        let club = game.openings[0]
        try game.acceptJob(club)
        let before = game.clubs[club].players
        game.campWork = nil
        game.runTrainingCamp()
        XCTAssertEqual(game.clubs[club].players, before, "Without held-back work or a new class, camp changes no one.")
        XCTAssertEqual(game.campReport?.players, [])
    }
}
