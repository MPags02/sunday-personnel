import XCTest
@testable import PersonnelCore

final class QuarterbackReadSampleTests: XCTestCase {
    func testStyleDescribesPreferenceAndTheCoordinatorSwitchesToObservedThrows() {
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
        XCTAssertTrue(fromFilm.coverageNote.contains("Base pressure"))
        XCTAssertTrue(fromFilm.coverageNote.contains("3 · 30 total attempts (charted attempt count unavailable)"))
        line.film?.deepAttempts = 8
        game.statistics[qb.id] = line
        XCTAssertTrue(game.weeklyPlan(for: defense, against: offense).coverageNote.contains("More five-man rushes"))
        line.film = nil
        game.statistics[qb.id] = line
        XCTAssertTrue(game.weeklyPlan(for: defense, against: offense).coverageNote.contains("Route film unavailable"))
        XCTAssertFalse(game.weeklyPlan(for: defense, against: offense).coverageNote.contains("0/30"))
    }

    func testPressureByFirstReadIncludesSacksAndOutletsAndSurvivesTotalsAndLegacyMerges() throws {
        let clubs = Career(seed: 18059).clubs
        var career = PlayerLine()
        var seen = Set<String>()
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
            XCTAssertEqual(sample.deepPressures, deep.filter { $0.pass!.pressured }.count)
            XCTAssertEqual(sample.shortPressures, short.filter { $0.pass!.pressured }.count)
            XCTAssertEqual(sample.attempts, line.attempts)
            XCTAssertEqual(line.downfieldThrowEvidence, "Downfield-route throws · \(line.film!.deepAttempts)/\(line.attempts) attempts")
            XCTAssertTrue(line.supportingFacts(at: .qb).contains(try XCTUnwrap(sample.pressureSummary)))
            XCTAssertFalse(line.headline(at: .qb).contains("pressures by first read"))
            for e in deep {
                if e.kind == .sack { seen.insert("sack") }
                if e.pass?.target == .outlet { seen.insert("outlet") }
                if e.pass?.secondRead?.targeted == true { seen.insert("second read") }
            }
            career.add(line)
        }
        XCTAssertEqual(seen, ["sack", "outlet", "second read"])
        let aggregated = try XCTUnwrap(career.film?.quarterbackReads)
        XCTAssertEqual(aggregated.attempts, career.attempts)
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
