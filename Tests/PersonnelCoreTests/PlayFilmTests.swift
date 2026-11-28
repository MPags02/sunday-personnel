import XCTest
@testable import PersonnelCore

final class PlayFilmTests: XCTestCase {
    func testPressureCoverageAndBreakupsFollowTheActualThrow() throws {
        let career = Career(seed: 211)
        let name = career.filmNameLookup()
        var seen = Set<String>()
        for seed in 1...192 {
            let home = career.clubs[seed % 32], away = career.clubs[(seed + 7) % 32]
            var simulation = try FootballGame(home: home, away: away, seed: UInt64(seed))
            let game = simulation.finish()
            let teamBreakups = game.events.compactMap { $0.pass?.breakupByID }
            XCTAssertEqual(game.players.values.reduce(0) { $0 + ($1.passBreakups ?? 0) }, teamBreakups.count)
            XCTAssertEqual(game.players.values.reduce(0) { $0 + ($1.interceptionsMade ?? 0) }, game.events.filter { $0.kind == .interception }.count)
            for play in game.events {
                guard let pass = play.pass else { continue }
                let defense = play.offenseID == home.id ? away.id : home.id
                let film = play.film(name: name)
                let rows = Dictionary(uniqueKeysWithValues: film.credits.map { ($0.label, $0.value) })
                let chart = Dictionary(uniqueKeysWithValues: film.chart.map { ($0.label, $0.value) })
                XCTAssertEqual(rows["Pressure"], pass.pressured ? play.rusherID.map(name) : nil)
                let defender = pass.target == .outlet ? pass.outletCoverage?.defenderID : (pass.target == nil ? nil : play.coverID)
                XCTAssertEqual(rows["In coverage"] ?? chart["In coverage"], defender.map(name))
                if play.kind == .interception {
                    XCTAssertEqual(defender, play.defenderID)
                    XCTAssertEqual(rows["Interception"], defender.map(name))
                    XCTAssertEqual(BoxStat.passesDefended.contribution(play, for: defense), 1)
                    if pass.pressured { seen.insert("pressured interception") }
                }
                if pass.target == .outlet && defender != play.coverID { seen.insert("switch to outlet defender") }
                if pass.breakupByID != nil {
                    XCTAssertEqual(pass.breakupByID, defender)
                    XCTAssertEqual(rows["Breakup"], defender.map(name))
                    XCTAssertNil(rows["In coverage"])
                    XCTAssertNotNil(pass.breakupContact)
                    XCTAssertEqual(pass.result, .incomplete)
                    XCTAssertNotEqual(pass.drop, true)
                    XCTAssertFalse(pass.outletCoverage?.open ?? pass.separated)
                    XCTAssertEqual(BoxStat.passesDefended.contribution(play, for: defense), 1)
                    XCTAssertNil(BoxStat.passesDefended.contribution(play, for: play.offenseID))
                    seen.insert(pass.target == .outlet ? "outlet breakup" : "primary breakup")
                }
                if pass.drop == true { XCTAssertNil(pass.breakupByID); seen.insert("drop") }
                if pass.result == .sacked { XCTAssertNil(rows["In coverage"]); seen.insert("sack") }
                XCTAssertFalse(film.result.contains(pass.observation))
            }
        }
        XCTAssertEqual(seen, ["pressured interception", "switch to outlet defender", "primary breakup", "outlet breakup", "drop", "sack"])
    }

    func testOlderOutletWithNoRecordedDefenderDoesNotBorrowTheDeepSafety() throws {
        var play = PlayEvent(id: 9, quarter: 4, seconds: 59, offenseID: 1, down: 3, toGo: 9, spot: 38, kind: .incompletion, yards: 0)
        play.targetID = 11
        play.firstReadID = 12
        play.coverID = 99
        play.rusherID = 27
        play.pass = PassEvidence(lookedDeep: true, target: .outlet, routeTime: 3, pressureTime: 2, actionTime: 2,
                                 separated: false, pressured: true, result: .incomplete, yards: 0)
        let old = try JSONDecoder().decode(PlayEvent.self, from: JSONEncoder().encode(play))
        let film = old.film(name: { "Player \($0)" })
        XCTAssertEqual(film.credits.map(\.line), ["Target: Player 11", "Pressure: Player 27"])
        XCTAssertFalse(film.credits.contains { $0.label == "Breakup" })
        XCTAssertTrue(film.chart.contains { $0.line == "QB decision: 2.00 s" })
    }
}
