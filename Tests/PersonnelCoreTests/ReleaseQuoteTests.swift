import XCTest
@testable import PersonnelCore

final class ReleaseQuoteTests: XCTestCase {
    private func hired() throws -> (career: Career, club: Int) {
        var career = Career(seed: 918)
        let club = career.openings[1]
        try career.acceptJob(club)
        return (career, club)
    }

    /// The quote must say what the release then does, for every player on the roster it can quote.
    func testQuoteMatchesTheLedgerAfterTheRelease() throws {
        let (career, club) = try hired()
        var quoted = 0
        for player in career.clubs[club].players {
            guard let quote = career.releaseQuote(for: player.id) else { continue }
            quoted += 1
            let deal = try XCTUnwrap(career.market?.contracts[player.id])
            XCTAssertEqual(quote.salary, deal.current)
            XCTAssertEqual(quote.years.first?.year, career.personnelYear)
            var after = career
            try after.release(player.id)
            let before = try XCTUnwrap(career.market), ledger = try XCTUnwrap(after.market)
            XCTAssertEqual(quote.capRoomNow, before.capRoom(for: career.clubs[club]))
            XCTAssertEqual(quote.capRoomAfter, ledger.capRoom(for: after.clubs[club]))
            XCTAssertEqual(quote.capRoomAfter - quote.capRoomNow, quote.years[0].savings)
            for line in quote.years {
                let offset = line.year - career.personnelYear
                XCTAssertEqual(line.savings, before.committed(career.clubs[club], year: offset) - ledger.committed(after.clubs[club], year: offset))
                XCTAssertGreaterThanOrEqual(line.deadCap, 0)
            }
            let added = (ledger.dead[club] ?? []).reduce(0, +) - (before.dead[club] ?? []).reduce(0, +)
            XCTAssertEqual(quote.deadCapTotal, added)
            XCTAssertEqual(quote.waivers, ledger.reserves?.waivers.contains { $0.id == player.id } ?? false)
        }
        XCTAssertGreaterThan(quoted, 20)
    }

    func testGuaranteedMoneyStaysAsDeadCapAndTheRestIsSaved() throws {
        var (career, club) = try hired()
        let player = try XCTUnwrap(career.clubs[club].players.first { career.market?.contracts[$0.id] != nil })
        career.market?.contracts[player.id] = try Deal(annual: 4_000, years: 3, guaranteed: 5_000, shape: .even)
        let quote = try XCTUnwrap(career.releaseQuote(for: player.id))
        XCTAssertEqual(quote.guaranteed, 5_000)
        XCTAssertEqual(quote.deadCapTotal, 5_000)
        XCTAssertEqual(quote.years.map(\.capNumber), [4_000, 4_000, 4_000])
        XCTAssertEqual(quote.years.reduce(0) { $0 + $1.savings }, 7_000)
        let lines = career.contractYearLines(for: player.id)
        XCTAssertEqual(lines.map(\.salary), [4_000, 4_000, 4_000])
        XCTAssertEqual(lines.reduce(0) { $0 + $1.guaranteed }, 5_000)
        XCTAssertEqual(lines.map(\.year), Array(career.personnelYear..<career.personnelYear + 3))
    }

    func testAnAgreedExtensionAddsItsYearsAndGuarantee() throws {
        var (career, club) = try hired()
        let player = try XCTUnwrap(career.clubs[club].players.first { career.market?.contracts[$0.id] != nil })
        career.market?.contracts[player.id] = try Deal(annual: 3_000, years: 1, guaranteed: 1_000, shape: .even)
        career.market?.extensions[player.id] = try Deal(annual: 5_000, years: 2, guaranteed: 2_000, shape: .even)
        let quote = try XCTUnwrap(career.releaseQuote(for: player.id))
        XCTAssertEqual(quote.guaranteed, 3_000)
        XCTAssertEqual(quote.deadCapTotal, 3_000)
        XCTAssertEqual(quote.years.count, 3)
        let lines = career.contractYearLines(for: player.id)
        XCTAssertEqual(lines.map(\.fromExtension), [false, true, true])
    }

    func testAQuoteNeverChangesTheCareer() throws {
        let (career, club) = try hired()
        let player = try XCTUnwrap(career.clubs[club].players.first)
        let roster = career.clubs[club].players.map(\.id), dead = career.market?.dead[club]
        _ = career.releaseQuote(for: player.id)
        XCTAssertNil(career.releaseBlock(for: player.id))
        XCTAssertEqual(career.clubs[club].players.map(\.id), roster)
        XCTAssertEqual(career.market?.dead[club], dead)
        XCTAssertNotNil(career.releaseBlock(for: -1))
    }
}
