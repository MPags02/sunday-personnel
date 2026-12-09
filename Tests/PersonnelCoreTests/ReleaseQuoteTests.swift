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

    func testPayrollSavingsMatchTheFullQuotesAcrossPhasesAndLedgerFormats() throws {
        var (career, club) = try hired()
        let roster = career.clubs[club].players.map(\.id)
        let veteran = roster[0], expiring = roster[1], formerBonus = roster[2]
        var original = try Deal(annual: 4_000, years: 2, guaranteed: 2_000, shape: .even)
        original.proration = nil
        var expired = original
        expired.salaries = []
        expired.guaranteed = 0
        let extensionDeal = try Deal(annual: 4_500, years: 3, guaranteed: 5_400, shape: .even)
        career.market?.contracts[veteran] = original
        career.market?.contracts[expiring] = expired
        career.market?.extensions[veteran] = extensionDeal
        career.market?.extensions[expiring] = extensionDeal
        career.market?.bonusProration = [
            veteran: BonusProration(club: club, charges: [6_000, 6_000]),
            formerBonus: BonusProration(club: (club + 1) % 32, charges: [200, 200]),
        ]

        func assertMatches(_ career: Career, file: StaticString = #filePath, line: UInt = #line) {
            let full = career.clubs[club].players.reduce(into: [Int: Int]()) { quotes, player in
                quotes[player.id] = career.releaseQuote(for: player.id)?.years.first?.savings
            }
            XCTAssertEqual(career.payrollReleaseSavings(), full, file: file, line: line)
        }
        for phase in [LeaguePhase.season, .retention, .freeAgency, .camp, .draft, .review] {
            career.market?.phase = phase
            assertMatches(career)
            if phase == .draft || phase == .review { XCTAssertTrue(career.payrollReleaseSavings().isEmpty) }
        }

        career.market?.phase = .season
        career.market?.dead[club] = [10_000_000]
        XCTAssertNil(career.payrollReleaseSavings()[veteran])
        assertMatches(career)
        career.clubs[club].players = Array(career.clubs[club].players.prefix(22))
        XCTAssertTrue(career.payrollReleaseSavings().isEmpty)
        assertMatches(career)
    }

    func testPayrollSavingsMatchFullQuotesOnAnExpandedCampRoster() throws {
        var (career, club) = try hired()
        career.market?.phase = .camp
        let active = Array(career.clubs[club].players.prefix(52))
        let extras = Array(try XCTUnwrap(career.market?.freeAgents).prefix(3))
        XCTAssertEqual(active.count, 52)
        XCTAssertEqual(extras.count, 3)
        career.clubs[club].players = active + extras
        for player in active {
            career.market?.contracts[player.id] = try Deal(annual: 3_000, years: 1, guaranteed: 0, shape: .even)
        }
        let salaries = [2_600, 1_800, 1_200]
        for (index, player) in extras.enumerated() {
            career.market?.contracts[player.id] = try Deal(annual: salaries[index], years: 1,
                                                        guaranteed: index == 2 ? 200 : 0, shape: .even)
        }

        let savings = career.payrollReleaseSavings()
        for player in active + extras {
            let quote = try XCTUnwrap(career.releaseQuote(for: player.id))
            XCTAssertEqual(savings[player.id], quote.capRoomAfter - quote.capRoomNow)
        }

        career.market?.reserves = ReserveLists()
        career.market?.reserves?.injured[club] = [active[0]]
        let duplicated = try XCTUnwrap(career.releaseQuote(for: active[0].id))
        XCTAssertEqual(career.payrollReleaseSavings()[active[0].id], duplicated.capRoomAfter - duplicated.capRoomNow)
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

    func testReleasePreviewMatchesRealReleasesWithBonusesExtensionsAndWaivers() throws {
        var (career, club) = try hired()
        career.clubs[club].players[0].age = 24
        career.clubs[club].players[1].age = 28
        let young = career.clubs[club].players[0]
        let veteran = career.clubs[club].players[1]
        let contract = try Deal(annual: 8_000, years: 2, guaranteed: 1_000, shape: .even)
        let extensionDeal = try Deal(annual: 4_500, years: 3, guaranteed: 1_500, shape: .even)
        career.market?.reserves = ReserveLists()
        // A restored career can still have an old reserve assignment alongside the active one.
        career.market?.reserves?.injured[club] = [young]
        for athlete in [young, veteran] {
            career.market?.contracts[athlete.id] = contract
            career.market?.extensions[athlete.id] = extensionDeal
        }
        career.market?.bonusProration = [
            young.id: BonusProration(club: club, charges: [150, 300]),
            veteran.id: BonusProration(club: (club + 1) % 32, charges: [200, 400]),
        ]

        for phase in [LeaguePhase.season, .retention, .freeAgency, .camp] {
            career.market?.phase = phase
            let original = try XCTUnwrap(career.market)
            for athlete in [young, veteran] {
                let quote = try XCTUnwrap(career.releaseQuote(for: athlete.id))
                XCTAssertNil(career.releaseBlock(for: athlete.id))
                var released = career
                try released.release(athlete.id)
                let posted = try XCTUnwrap(released.market)
                let capRoom = original.capRoom(for: career.clubs[club])
                let afterRoom = posted.capRoom(for: released.clubs[club])
                XCTAssertEqual(quote.capRoomNow, capRoom)
                XCTAssertEqual(quote.capRoomAfter, afterRoom)
                XCTAssertEqual(quote.guaranteed, contract.guaranteed + extensionDeal.guaranteed)
                XCTAssertEqual(quote.waivers, posted.reserves?.waivers.contains { $0.id == athlete.id } ?? false)
                XCTAssertEqual(quote.waivers, athlete.id == young.id)

                let before = original.dead[club] ?? [], after = posted.dead[club] ?? []
                let span = max(contract.years + extensionDeal.years, after.count, 1)
                let lines: [ReleaseQuote.Year] = (0..<span).compactMap { offset in
                    let charge = (after.indices.contains(offset) ? after[offset] : 0)
                        - (before.indices.contains(offset) ? before[offset] : 0)
                    let saved = original.committed(career.clubs[club], year: offset)
                        - posted.committed(released.clubs[club], year: offset)
                    guard offset == 0 || charge != 0 || saved != 0 else { return nil }
                    return ReleaseQuote.Year(year: career.personnelYear + offset, capNumber: saved + charge, deadCap: charge)
                }
                XCTAssertEqual(quote.years, lines)
                XCTAssertEqual(career.market, original)
            }
        }

        career.market?.phase = .draft
        XCTAssertEqual(career.releaseBlock(for: young.id), "Releases reopen after the draft.")
        career.market?.phase = .review
        XCTAssertEqual(career.releaseBlock(for: young.id), "Releases reopen when the retention period opens.")
        XCTAssertNil(career.releaseQuote(for: young.id))
        career.market?.phase = .season
        career.market?.bonusProration?[young.id] = BonusProration(club: club, charges: [150, 20_000])
        career.market?.dead[club] = [10_000_000]
        XCTAssertEqual(career.releaseBlock(for: young.id), DealError.overCap.localizedDescription)
        XCTAssertNil(career.releaseQuote(for: young.id))
        career.clubs[club].players = Array(career.clubs[club].players.prefix(22))
        XCTAssertEqual(career.releaseBlock(for: young.id), "The active roster cannot drop below 22 players.")
        XCTAssertNil(career.releaseQuote(for: young.id))
    }
}
