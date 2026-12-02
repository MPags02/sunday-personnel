import XCTest
@testable import PersonnelCore

final class FranchiseTagPriceTests: XCTestCase {
    /// The same pool the tender price uses: active, injured and practice players under contract,
    /// at this league year's cap number.
    private func annuals(at position: Position, in game: Career, excluding: Set<Int> = []) -> [Int] {
        let ledger = game.market!
        var signed = game.clubs.flatMap(\.players)
        if let reserves = ledger.reserves {
            signed += reserves.injured.values.flatMap { $0 } + reserves.practice.values.flatMap { $0 }
        }
        return signed.filter { $0.position == position && !excluding.contains($0.id) }
            .compactMap { ledger.contracts[$0.id]?.tagCapNumber }.sorted(by: >)
    }

    private func topFiveMean(_ values: [Int]) -> Int {
        let top = values.prefix(5)
        return top.reduce(0, +) / max(1, top.count)
    }

    func testAnEarlierTenderNeverSetsTheNextTagButAnOrdinaryTopContractStillDoes() throws {
        var game = Career(seed: 58_011)
        let user = game.openings[0]
        try game.acceptJob(user)
        while !game.seasonEnded { try game.advanceWeek() }
        // Settled waivers could move players before the price is frozen. Keep the pool fixed for this check.
        game.market?.reserves?.waivers = []
        let rivals = game.clubs.map(\.id).filter { $0 != user }
        let passer = try XCTUnwrap(game.clubs[rivals[0]].depth(at: .qb).first)
        let receiver = try XCTUnwrap(game.clubs[rivals[1]].depth(at: .wr).first)
        // Each tender is far above every ordinary deal at its position, so it would lead any top five.
        for (player, position) in [(passer, Position.qb), (receiver, .wr)] {
            let price = (annuals(at: position, in: game).first ?? 750) * 2
            game.market?.contracts[player.id] = try Deal(annual: price, years: 1, guaranteed: price, shape: .even)
        }
        let tenders: Set<Int> = [passer.id, receiver.id]
        let ordinary = [Position.qb, .wr].map { topFiveMean(annuals(at: $0, in: game, excluding: tenders)) }
        let unmarked = [Position.qb, .wr].map { topFiveMean(annuals(at: $0, in: game)) }
        XCTAssertNotEqual(ordinary, unmarked)
        // The played season paid every salary. The survey still reads the cap numbers it booked.
        XCTAssertGreaterThan(ordinary.min() ?? 0, 750)

        var tagged = game
        tagged.market?.taggedPlayers = [rivals[0]: passer.id, rivals[1]: receiver.id]
        try tagged.openRetention()
        XCTAssertEqual(tagged.market?.frozenTagPrices?["QB"], ordinary[0])
        XCTAssertEqual(tagged.market?.frozenTagPrices?["WR"], ordinary[1])
        XCTAssertEqual(tagged.market?.taggedPlayers, [:])

        // A save without tag marks treats every contract as an ordinary deal, so the same top contract sets the price.
        var older = game
        older.market?.taggedPlayers = nil
        try older.openRetention()
        XCTAssertEqual(older.market?.frozenTagPrices?["QB"], unmarked[0])
        XCTAssertEqual(older.market?.frozenTagPrices?["WR"], unmarked[1])
    }

    /// A fresh league at the end of its first season, without simulating the games.
    private func closedFirstSeason(seed: UInt64) throws -> Career {
        var game = Career(seed: seed)
        try game.acceptJob(game.openings[0])
        game.week = 23
        game.market?.phase = .review
        game.market?.reserves?.waivers = []
        return game
    }

    /// Each signed player's salary for the season about to be paid, read before any week is paid.
    private func unpaidSalaries(at position: Position, in game: Career) -> [Int] {
        let ledger = game.market!
        var signed = game.clubs.flatMap(\.players)
        if let reserves = ledger.reserves {
            signed += reserves.injured.values.flatMap { $0 } + reserves.practice.values.flatMap { $0 }
        }
        return signed.filter { $0.position == position }.compactMap { player in
            ledger.contracts[player.id].flatMap { $0.developmentalPay == nil ? $0.salaries.first : nil }
        }.filter { $0 > 0 }.sorted(by: >)
    }

    /// Pay all 18 salary weeks, as a played season does before the league year closes.
    private func paySeason(_ game: inout Career) throws {
        for week in 1...18 { game.market?.recordActiveWeek(week, clubs: game.clubs) }
        let passer = try XCTUnwrap(game.clubs[try XCTUnwrap(game.userClub)].depth(at: .qb).first)
        XCTAssertEqual(game.market?.contracts[passer.id]?.current, 0)
    }

    func testTheTagAveragesTheLastFiveLeagueYearsAsSharesOfEachYearsCap() throws {
        var game = try closedFirstSeason(seed: 204_001)
        let year = game.year
        let current = topFiveMean(unpaidSalaries(at: .qb, in: game))
        try paySeason(&game)
        let cap = try XCTUnwrap(game.market?.cap)
        // Six earlier years are on file. Only the latest four join the year now closing. One year had half the cap,
        // so its smaller dollar average is the same share of its cap as a full-cap year at twice the amount.
        let shares = [0.40, 0.10, 0.12, 0.14, 0.16, 0.18]
        game.market?.tagSalaryYears = shares.enumerated().map { index, share in
            let yearCap = index == 2 ? cap / 2 : cap
            return TagSalaryYear(year: year - 6 + index, cap: yearCap,
                                 averages: ["QB": Int((share * Double(yearCap)).rounded()), "WR": 9_000])
        }
        try game.openRetention()
        let window = (shares.suffix(4).map { Int(($0 * Double(cap)).rounded()) } + [current]).map { Double($0) / Double(cap) }
        let expected = Int((window.reduce(0, +) / 5 * Double(cap)).rounded())
        XCTAssertEqual(game.market?.frozenTagPrices?["QB"], expected)
        XCTAssertNotEqual(expected, current)
        let filed = try XCTUnwrap(game.market?.tagSalaryYears)
        XCTAssertEqual(filed.map(\.year), Array((year - 4)...year))
        XCTAssertEqual(filed.last?.averages["QB"], current)
        XCTAssertEqual(filed.last?.cap, cap)
        // The new spring's price applies to every tag decision, including the GM's quote.
        let passer = try XCTUnwrap(game.clubs.flatMap(\.players).first { $0.position == .qb && game.market?.contracts[$0.id] != nil })
        XCTAssertEqual(game.market?.tagPrice(passer, clubs: game.clubs),
                       max(750, expected, (game.market?.contracts[passer.id]?.regularMarketAnnual ?? 750) * 120 / 100))
    }

    func testACareerWithFewerYearsOnFileAveragesTheYearsItHas() throws {
        var game = try closedFirstSeason(seed: 204_002)
        let current = topFiveMean(unpaidSalaries(at: .wr, in: game))
        try paySeason(&game)
        var older = game
        let cap = try XCTUnwrap(game.market?.cap)
        let earlier = current / 2
        game.market?.tagSalaryYears = [TagSalaryYear(year: game.year - 1, cap: cap, averages: ["WR": earlier])]
        try game.openRetention()
        XCTAssertEqual(game.market?.frozenTagPrices?["WR"], Int((Double(earlier + current) / 2).rounded()))
        XCTAssertEqual(game.market?.tagSalaryYears?.count, 2)

        // An older save has no years on file. Its first spring uses only the league year that just closed.
        let closing = older.year
        older.market?.tagSalaryYears = nil
        try older.openRetention()
        XCTAssertEqual(older.market?.frozenTagPrices?["WR"], current)
        XCTAssertEqual(older.market?.tagSalaryYears?.map(\.year), [closing])
    }

    func testEachYearIsFiledAtItsCapNumberRatherThanTheAnnualRate() throws {
        var game = try closedFirstSeason(seed: 204_003)
        let passer = try XCTUnwrap(game.clubs[try XCTUnwrap(game.userClub)].depth(at: .qb).first)
        let top = (unpaidSalaries(at: .qb, in: game).first ?? 750) * 2
        // Front-loading pays more than the annual rate this season. That season's cap number is what the tag surveys.
        let front = try Deal(annual: top, years: 3, guaranteed: top, shape: .front)
        XCTAssertGreaterThan(front.current, top)
        game.market?.contracts[passer.id] = front
        let expected = topFiveMean(unpaidSalaries(at: .qb, in: game))
        XCTAssertEqual(unpaidSalaries(at: .qb, in: game).first, front.current)
        // The salary is spent by the time the league year closes, so the survey reads what the season booked.
        try paySeason(&game)
        try game.openRetention()
        XCTAssertEqual(game.market?.tagSalaryYears?.last?.averages["QB"], expected)
        XCTAssertEqual(game.market?.frozenTagPrices?["QB"], expected)
    }

    func testOlderSavesWithoutTagYearsStillLoadAndNewYearsSurviveSaving() throws {
        var game = try closedFirstSeason(seed: 204_004)
        try game.openRetention()
        let market = try XCTUnwrap(game.market)
        XCTAssertNotNil(market.tagSalaryYears)
        let encoded = try JSONEncoder().encode(market)
        XCTAssertEqual(try JSONDecoder().decode(LeagueMarket.self, from: encoded).tagSalaryYears, market.tagSalaryYears)
        var older = market
        older.tagSalaryYears = nil
        let olderData = try JSONEncoder().encode(older)
        XCTAssertFalse(String(decoding: olderData, as: UTF8.self).contains("tagSalaryYears"))
        XCTAssertNil(try JSONDecoder().decode(LeagueMarket.self, from: olderData).tagSalaryYears)
    }
}
