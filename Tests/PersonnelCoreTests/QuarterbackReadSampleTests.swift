import XCTest
@testable import PersonnelCore

final class QuarterbackReadSampleTests: XCTestCase {
    private func sample(deep: Int, short: Int, deepPressures: Int, shortPressures: Int, attempts: Int) throws -> QuarterbackReadSample {
        let fields = ["deep": deep, "short": short, "deepPressures": deepPressures, "shortPressures": shortPressures, "attempts": attempts]
        return try JSONDecoder().decode(QuarterbackReadSample.self, from: JSONEncoder().encode(fields))
    }

    func testWeeklyNotesNameEachPlayerWithTheGMsReadOfHim() throws {
        var game = Career(seed: 18059)
        try game.acceptJob(game.openings[0])
        let user = try XCTUnwrap(game.userClub)
        let rival = game.clubs.indices.first { $0 != user }!
        let passer = try XCTUnwrap(game.clubs[user].depth(at: .qb).first { $0.weeksOut == 0 })
        // The rival's coverage plan names the GM's quarterback with the GM's own read, kept on one line.
        let named = game.inlineNameWithOverall(passer, observer: user)
        XCTAssertEqual(named, "\(passer.name) (\(game.marketLine(for: passer, observer: user).range.replacingOccurrences(of: "–", with: "\u{2060}–\u{2060}"))\u{00A0}OVR)")
        XCTAssertTrue(game.weeklyPlan(for: rival, against: user).coverageNote.contains(named))
        // The GM's own protection note either names both sides of the matchup it worries about or states the base plan
        // that the planned extra protection row shows.
        let plan = game.weeklyPlan(for: user, against: rival)
        XCTAssertEqual(game.weeklyGameTeam(for: user, against: rival), plan.team)
        XCTAssertEqual(game.weeklyGameTeam(for: rival, against: user), game.weeklyPlan(for: rival, against: user).team)
        let share = Int((plan.team.plan.baseProtectionShare * 100).rounded())
        if plan.protectionNote.hasPrefix("No rusher") {
            XCTAssertTrue(plan.protectionNote.contains("extra blockers on \(share)% of dropbacks"))
        } else {
            XCTAssertTrue(plan.protectionNote.contains("OVR)"))
        }
        XCTAssertFalse(plan.protectionNote.contains(" OVR"))
    }

    func testStyleDescribesPreferenceAndTheCoordinatorSwitchesToObservedThrows() throws {
        var game = Career(seed: 18059)
        let offense = 2, defense = 5
        let qb = game.clubs[offense].depth(at: .qb).first!
        let i = game.clubs[offense].players.firstIndex { $0.id == qb.id }!
        game.clubs[offense].players[i].style.vertical = 0.95
        game.clubs[defense].plan.defense = .press
        var line = PlayerLine()
        line.film = FilmCounts()
        line.film?.deepLooks = 20 // Looking downfield can end in a sack or outlet.
        line.film?.deepAttempts = 3
        line.attempts = 29
        game.statistics[qb.id] = line
        let scouting = game.weeklyPlan(for: defense, against: offense)
        XCTAssertTrue(scouting.coverageNote.contains("More five-man rushes"))
        XCTAssertTrue(scouting.coverageNote.contains("Scouting · Looks downfield first"))
        line.attempts = 30
        game.statistics[qb.id] = line
        let fromFilm = game.weeklyPlan(for: defense, against: offense)
        XCTAssertTrue(fromFilm.coverageNote.contains("More five-man rushes"))
        XCTAssertTrue(fromFilm.coverageNote.contains("Scouting · Looks downfield first"))
        XCTAssertTrue(fromFilm.coverageNote.contains("3 · 30 total attempts (charted attempt count unavailable)"))
        line.film?.quarterbackReads = try sample(deep: 20, short: 14, deepPressures: 8, shortPressures: 2, attempts: 30)
        game.statistics[qb.id] = line
        let complete = game.weeklyPlan(for: defense, against: offense)
        XCTAssertEqual(game.weeklyGameTeam(for: defense, against: offense), complete.team)
        XCTAssertTrue(complete.coverageNote.contains("Base pressure"))
        XCTAssertTrue(complete.coverageNote.contains("3/30 attempts"))
        line.film?.quarterbackReads = try sample(deep: 8, short: 6, deepPressures: 3, shortPressures: 1, attempts: 12)
        game.statistics[qb.id] = line
        let partial = game.weeklyPlan(for: defense, against: offense)
        XCTAssertTrue(partial.coverageNote.contains("partial route chart"))
        XCTAssertTrue(partial.coverageNote.contains("Scouting · Looks downfield first"))
        game.clubs[offense].players[i].style.vertical = 0.15
        line.film?.deepAttempts = 8
        game.statistics[qb.id] = line
        XCTAssertTrue(game.weeklyPlan(for: defense, against: offense).coverageNote.contains("More five-man rushes"))
        line.film = nil
        game.statistics[qb.id] = line
        XCTAssertTrue(game.weeklyPlan(for: defense, against: offense).coverageNote.contains("Route film unavailable"))
        XCTAssertTrue(game.weeklyPlan(for: defense, against: offense).coverageNote.contains("Scouting · Prefers a quick first read"))
        XCTAssertFalse(game.weeklyPlan(for: defense, against: offense).coverageNote.contains("0/30"))
    }

    func testClockManagementLeavesTheQuarterbacksRouteSampleIntact() throws {
        var attempts = PlayerLine()
        attempts.attempts = 30
        attempts.film = FilmCounts()
        attempts.film?.deepAttempts = 7
        attempts.film?.quarterbackReads = try sample(deep: 12, short: 19, deepPressures: 6, shortPressures: 4, attempts: 30)
        var spike = PlayerLine()
        spike.attempts = 1
        spike.spikes = 1
        XCTAssertNil(spike.downfieldThrowEvidence)
        attempts.add(spike)
        XCTAssertEqual(attempts.attempts, 31)
        XCTAssertEqual(attempts.frequentlyThrowsDownfield, false)
        XCTAssertEqual(attempts.downfieldThrowEvidence, "Downfield-route throws · 7/30 attempts excluding spikes")

        var historical = PlayerLine()
        historical.attempts = 4
        attempts.add(historical)
        XCTAssertNil(attempts.frequentlyThrowsDownfield)
        XCTAssertTrue(attempts.downfieldThrowEvidence?.contains("partial route chart") == true)
    }

    func testPressureCoachUsesFirstReadFilmEvenWhenFewThrowsReachTheDownfieldRoute() throws {
        var game = Career(seed: 18059)
        let qb = game.clubs[2].depth(at: .qb).first!
        var line = PlayerLine()
        line.attempts = 315
        line.film = FilmCounts()
        line.film?.deepAttempts = 72
        // Cole Briggs' season: pressure on 97 of 159 downfield reads and 25 of 216 short reads.
        line.film?.quarterbackReads = try sample(deep: 159, short: 216, deepPressures: 97, shortPressures: 25, attempts: 315)
        game.statistics[qb.id] = line
        game.clubs[5].plan.defense = .press
        let pressure = game.weeklyPlan(for: 5, against: 2)
        XCTAssertTrue(pressure.coverageNote.contains("Downfield 97/159 · Short 25/216"))
        XCTAssertGreaterThan(pressure.team.plan.blitzRate ?? 0, game.clubs[5].plan.blitzRate ?? 0.48)
        game.clubs[5].plan.defense = .quarters
        XCTAssertTrue(game.weeklyPlan(for: 5, against: 2).coverageNote.contains("Base pressure"))
        game.clubs[5].plan.defense = .press
        for reads in [
            try sample(deep: 11, short: 14, deepPressures: 9, shortPressures: 1, attempts: 20),
            try sample(deep: 159, short: 216, deepPressures: 42, shortPressures: 25, attempts: 315),
            try sample(deep: 159, short: 216, deepPressures: 97, shortPressures: 125, attempts: 315)
        ] {
            line.film?.quarterbackReads = reads
            game.statistics[qb.id] = line
            XCTAssertFalse(game.weeklyPlan(for: 5, against: 2).coverageNote.contains("Charted pressures by first read"))
        }
    }

    func testPressureByFirstReadIncludesSacksAndOutletsAndSurvivesTotalsAndLegacyMerges() throws {
        let clubs = Career(seed: 18059).clubs
        var career = PlayerLine()
        var seen = Set<String>()
        var chartedThrows = 0, officialAttempts = 0, observedSpikes = 0
        for seed in 1...24 {
            var sim = try FootballGame(home: clubs[2], away: clubs[8], seed: UInt64(seed))
            let result = sim.finish()
            let qb = clubs[2].depth(at: .qb).first!.id
            let snaps = result.events.filter { $0.passerID == qb && $0.pass != nil }
            let line = try XCTUnwrap(result.players[qb])
            let sample = try XCTUnwrap(line.film?.quarterbackReads)
            let deep = snaps.filter { $0.pass!.lookedDeep }, short = snaps.filter { !$0.pass!.lookedDeep }
            XCTAssertEqual(sample.deep, deep.count)
            XCTAssertEqual(sample.short, short.count)
            XCTAssertEqual(sample.deepPressures, deep.filter { $0.pass!.chartedPressure }.count)
            XCTAssertEqual(sample.shortPressures, short.filter { $0.pass!.chartedPressure }.count)
            let attempts = result.events.filter { $0.passerID == qb && [.completion, .incompletion, .interception].contains($0.kind) }
            let charted = attempts.filter { $0.pass != nil }.count
            let spikes = attempts.filter { $0.spike == true }.count
            XCTAssertEqual(charted + spikes, attempts.count)
            XCTAssertEqual(line.attempts, attempts.count)
            XCTAssertEqual(line.spikes ?? 0, spikes)
            XCTAssertEqual(sample.attempts, charted)
            let denominator = spikes == 0 ? "attempts" : "attempts excluding spikes"
            XCTAssertEqual(line.downfieldThrowEvidence, "Downfield-route throws · \(line.film!.deepAttempts)/\(charted) \(denominator)")
            chartedThrows += charted
            officialAttempts += attempts.count
            observedSpikes += spikes
            XCTAssertTrue(line.supportingFacts(at: .qb).contains(try XCTUnwrap(sample.pressureSummary)))
            XCTAssertFalse(line.headline(at: .qb).contains("pressures by first read"))
            for e in deep {
                if e.kind == .sack { seen.insert("sack") }
                if e.pass?.target == .outlet { seen.insert("outlet") }
                if e.pass?.secondRead?.targeted == true { seen.insert("second read") }
            }
            career.add(line)
        }
        // Put the offense in field-goal range with 29 seconds and no timeouts.
        // A clock-management sample should include these situations deliberately.
        let qb = clubs[2].depth(at: .qb).first!.id
        var lateDriveWithSpike = false
        for trial in 0..<160 {
            var game = try FootballGame(home: clubs[2], away: clubs[8], seed: UInt64(41600 + trial),
                                        fourthQuarterSeconds: 29, homeDriveAt: 75, homeTimeouts: 0,
                                        homeDeficit: trial % 3 + 1)
            let result = game.finish()
            guard let line = result.players[qb], (line.spikes ?? 0) > 0 else { continue }
            let attempts = result.events.filter { $0.passerID == qb && [.completion, .incompletion, .interception].contains($0.kind) }
            let charted = attempts.filter { $0.pass != nil }.count
            let spikes = attempts.filter { $0.spike == true }.count
            XCTAssertEqual(charted + spikes, attempts.count)
            XCTAssertEqual(line.film?.quarterbackReads?.attempts ?? 0, charted)
            XCTAssertEqual(line.spikes, spikes)
            chartedThrows += charted
            officialAttempts += attempts.count
            observedSpikes += spikes
            career.add(line)
            lateDriveWithSpike = true
            break
        }
        XCTAssertTrue(lateDriveWithSpike)
        XCTAssertEqual(seen, ["sack", "outlet", "second read"])
        let aggregated = try XCTUnwrap(career.film?.quarterbackReads)
        XCTAssertGreaterThan(observedSpikes, 0)
        XCTAssertEqual(career.spikes, observedSpikes)
        XCTAssertEqual(career.attempts, officialAttempts)
        XCTAssertEqual(aggregated.attempts, chartedThrows)
        XCTAssertEqual(aggregated.attempts + observedSpikes, career.attempts)
        XCTAssertEqual(aggregated.deepPressures + aggregated.shortPressures, career.film?.pressuredDropbacks)
        XCTAssertEqual(try PropertyListDecoder().decode(PlayerLine.self, from: PropertyListEncoder().encode(career)).film?.quarterbackReads, aggregated)
        var legacy = PlayerLine()
        legacy.attempts = 33
        legacy.film = FilmCounts()
        legacy.film?.deepLooks = 7
        legacy.film?.deepAttempts = 6
        XCTAssertNil(legacy.film?.quarterbackReads)
        XCTAssertFalse(legacy.supportingFacts(at: .qb).contains { $0.contains("pressures by first read") })
        var mixed = legacy
        mixed.add(career)
        XCTAssertEqual(mixed.film?.quarterbackReads, aggregated)
        XCTAssertTrue(mixed.downfieldThrowEvidence?.contains("partial route chart") == true)
        XCTAssertFalse(mixed.downfieldThrowEvidence?.contains("/\(mixed.attempts)") == true)
    }
}
