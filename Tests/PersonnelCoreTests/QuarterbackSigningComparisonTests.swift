import XCTest
@testable import PersonnelCore

final class QuarterbackSigningComparisonTests: XCTestCase {
    func testTheComparisonUsesAgeAndPositionOnlyWhenNegotiatingInSpring() throws {
        var game = Career(seed: 551_783)
        var passer = try XCTUnwrap(game.clubs[0].depth(at: .qb).first)
        var receiver = try XCTUnwrap(game.clubs[0].depth(at: .wr).first)
        receiver.age = 24
        passer.age = 23
        XCTAssertNil(game.springQuarterbackComparison(for: passer))
        game.market?.phase = .freeAgency
        XCTAssertNil(game.springQuarterbackComparison(for: receiver))
        let baseline = try XCTUnwrap(game.springQuarterbackComparison(for: passer))
        XCTAssertTrue(baseline.contains("two-year median"))
        XCTAssertTrue(baseline.contains("0–50 regular-season attempts"))
        XCTAssertTrue(baseline.contains("400+"))
        for age in [21, 22, 25, 26] {
            passer.age = age
            passer.skills.awareness = age.isMultiple(of: 2) ? 99 : 30
            let expected = (22...25).contains(age) ? baseline : nil
            XCTAssertEqual(game.springQuarterbackComparison(for: passer), expected)
            XCTAssertEqual(QuarterbackSigningComparison(player: passer, firstSeason: 2030, club: 2)?.benchmark, expected)
        }
        game.market?.phase = .camp
        passer.age = 24
        XCTAssertNil(game.springQuarterbackComparison(for: passer))
    }

    func testFiledWindowUsesOfficialAttemptsAndPreservesSeparateDealsAcrossReload() throws {
        var game = Career(seed: 551_783)
        var passer = try XCTUnwrap(game.clubs[0].depth(at: .qb).first)
        passer.age = 24
        let id = passer.id
        let initial = try XCTUnwrap(QuarterbackSigningComparison(player: passer, firstSeason: 2030, club: 2))
        let later = try XCTUnwrap(QuarterbackSigningComparison(player: passer, firstSeason: 2031, club: 3))
        XCTAssertTrue(game.quarterbackSigningNotes(for: id).isEmpty)
        game.year = 2029
        game.market?.fileQuarterbackComparison(initial, playerID: id)
        game.market?.fileQuarterbackComparison(initial, playerID: id)
        XCTAssertEqual(game.quarterbackSigningNotes(for: id).count, 1)
        XCTAssertTrue(game.quarterbackSigningNotes(for: id)[0].contains("starts in 2030"))
        game.year = 2030
        func attempts(_ count: Int) -> PlayerLine {
            var line = PlayerLine()
            line.attempts = count
            return line
        }
        game.statistics[id] = attempts(51)
        XCTAssertTrue(game.quarterbackSigningNotes(for: id)[0].contains("51 recorded regular-season attempts"))
        game.playerHistory = [id: [PlayerSeason(year: 2030, club: 2, line: attempts(51),
                                                 splits: [2: attempts(21), 3: attempts(30)])]]
        // Rollover can retain both the final live line and the filed totals. Count the complete season once.
        XCTAssertTrue(game.quarterbackSigningNotes(for: id)[0].contains("51 recorded regular-season attempts"))
        game.year = 2031
        game.market?.fileQuarterbackComparison(later, playerID: id)
        game.statistics[id] = attempts(349)
        let reloaded = try PropertyListDecoder().decode(Career.self, from: PropertyListEncoder().encode(game))
        let notes = reloaded.quarterbackSigningNotes(for: id)
        XCTAssertEqual(notes.count, 2)
        XCTAssertTrue(notes[0].contains("spring 2031"))
        XCTAssertTrue(notes[0].contains("349 recorded"))
        XCTAssertTrue(notes[1].contains("spring 2030"))
        XCTAssertTrue(notes[1].contains("400 recorded"))
        XCTAssertEqual(notes.filter { $0.contains(initial.benchmark) }.count, 1)
        XCTAssertTrue(notes.allSatisfy { $0.hasSuffix("so far") })
        game.week = 19
        let postseason = game.quarterbackSigningNotes(for: id)
        XCTAssertTrue(postseason[0].hasSuffix("so far"))
        XCTAssertFalse(postseason[1].hasSuffix("so far"))
        game.year = 2035
        game.statistics[id] = attempts(999)
        game.playerHistory?[id]?.append(PlayerSeason(year: 2031, club: 3, line: attempts(349)))
        XCTAssertEqual(game.quarterbackSigningNotes(for: id),
                       notes.map { $0.replacingOccurrences(of: " so far", with: "") })
    }

    func testAnEarlierSigningKeepsItsDistinctFiledBenchmark() throws {
        var game = Career(seed: 69_185)
        var passer = try XCTUnwrap(game.clubs[0].depth(at: .qb).first)
        passer.age = 24
        let later = try XCTUnwrap(QuarterbackSigningComparison(player: passer, firstSeason: 2031, club: 3))
        let archived = Data(#"{"firstSeason":2030,"club":2,"benchmark":"Earlier filed league comparison"}"#.utf8)
        let earlier = try JSONDecoder().decode(QuarterbackSigningComparison.self, from: archived)
        game.market?.fileQuarterbackComparison(earlier, playerID: passer.id)
        game.market?.fileQuarterbackComparison(later, playerID: passer.id)
        let notes = game.quarterbackSigningNotes(for: passer.id)
        XCTAssertEqual(notes.count, 2)
        XCTAssertTrue(notes[0].contains(later.benchmark))
        XCTAssertTrue(notes[1].contains(earlier.benchmark))
    }

    func testAnOlderUnsignedFileAndFailedOfferHaveNoInventedDatedProjection() throws {
        var game = Career(seed: 551_783)
        let id = game.clubs[0].depth(at: .qb)[0].id
        XCTAssertNil(game.market?.quarterbackSigningComparisons)
        let old = try PropertyListDecoder().decode(Career.self, from: PropertyListEncoder().encode(game))
        XCTAssertTrue(old.quarterbackSigningNotes(for: id).isEmpty)
        game.market?.phase = .freeAgency
        try game.acceptJob(game.openings[0])
        let cheap = try Deal(annual: 750, years: 1, guaranteed: 0, shape: .even)
        XCTAssertThrowsError(try game.makeOffer(to: id, deal: cheap))
        try game.resolveMarketRound()
        XCTAssertTrue(game.quarterbackSigningNotes(for: id).isEmpty)
    }
}
