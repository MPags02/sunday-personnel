import XCTest
@testable import PersonnelCore

/// Extension talks run from the new league year through the season, with any number of years left on the deal (#539).
/// Before this they were open only in retention and the season, and only in the last year of a contract.
final class ExtensionWindowTests: XCTestCase {
    /// The GM takes the best prospect by public rank at each of his turns until the draft ends.
    private func finishDraft(_ career: inout Career) throws {
        while career.market?.phase == .draft {
            let board = try XCTUnwrap(career.draft)
            let prospect = try XCTUnwrap(board.board.filter { $0.teamID == nil }.min { ($0.publicRank ?? 999) < ($1.publicRank ?? 999) })
            try career.chooseProspect(prospect.id)
        }
    }

    /// A veteran the rookie wait does not cover, with at least `years` left, who takes his agent's counter.
    private func extend(in career: inout Career, club: Int, yearsLeft: Int) throws -> (player: Athlete, before: Deal, terms: Deal)? {
        let ledger = try XCTUnwrap(career.market)
        let lowball = try Deal(annual: 750, years: 2, guaranteed: 750, shape: .even)
        let candidates = career.clubs[club].players.filter {
            (ledger.contracts[$0.id]?.years ?? 0) >= yearsLeft && ledger.extensions[$0.id] == nil && $0.age <= 29
                && career.extensionStatus(for: $0.id) == .open
        }.sorted { $0.id < $1.id }
        for player in candidates {
            var trial = career
            guard (try? trial.contractOutlook(for: player, club: club, deal: lowball, extending: true))?.fitsCap == true else { continue }
            try trial.negotiateExtension(player.id, deal: lowball)
            guard let counter = trial.agentCounter(for: player.id, extending: true),
                  (try? trial.contractOutlook(for: player, club: club, deal: counter.terms, extending: true))?.fitsCap == true,
                  (try? trial.offerExtension(player.id, deal: counter.terms)) != nil else { continue }
            let before = try XCTUnwrap(ledger.contracts[player.id])
            career = trial
            return (player, before, counter.terms)
        }
        return nil
    }

    func testExtensionsOpenFromRetentionThroughTheSeasonWithYearsLeft() throws {
        var career = Career(seed: 64511)
        let club = career.openings[0]
        try career.acceptJob(club)
        career.staffOffice?.secureJob = true
        while !career.seasonEnded { try career.advanceWeek() }

        // The season review belongs to neither league year.
        let signed = try XCTUnwrap(career.clubs[club].players.first { (career.market?.contracts[$0.id]?.years ?? 0) >= 2 })
        XCTAssertEqual(career.extensionStatus(for: signed.id), .closed(.leagueYearClosed))
        XCTAssertNotNil(career.extensionStatus(for: signed.id).reason)
        XCTAssertNil(career.resignRead(of: signed, club: club))

        var phases: [LeaguePhase] = []
        func check(_ label: String) throws {
            let phase = try XCTUnwrap(career.market?.phase)
            let first = career.personnelYear
            guard let made = try extend(in: &career, club: club, yearsLeft: 2) else {
                return XCTFail("\(label): no player with two years left would extend")
            }
            let ledger = try XCTUnwrap(career.market)
            // The deal he is playing on stands, and the new years follow it.
            XCTAssertEqual(ledger.contracts[made.player.id], made.before, label)
            XCTAssertEqual(ledger.extensions[made.player.id], made.terms, label)
            XCTAssertEqual(career.extensionStatus(for: made.player.id), .closed(.alreadyExtended), label)
            XCTAssertNotNil(first)
            phases.append(phase)
        }
        try career.openRetention()
        // A read of the talks is on hand for a player with years left, not only in his last year.
        let later = try XCTUnwrap(career.clubs[club].players.first {
            (career.market?.contracts[$0.id]?.years ?? 0) >= 2 && career.extensionStatus(for: $0.id) == .open
        })
        XCTAssertNotNil(career.resignRead(of: later, club: club))
        try check("retention")
        try career.openFreeAgency()
        try check("free agency")
        try career.beginDraft()
        if career.market?.phase == .draft { try check("draft") }
        try finishDraft(&career)
        try check("camp")
        XCTAssertTrue(phases.contains(.retention) && phases.contains(.freeAgency) && phases.contains(.camp))
    }

    func testTheExtensionOutlookStartsAfterTheYearsHeStillHas() throws {
        var career = Career(seed: 64512)
        let club = career.openings[0]
        try career.acceptJob(club)
        let ledger = try XCTUnwrap(career.market)
        XCTAssertEqual(ledger.phase, .season)
        let player = try XCTUnwrap(career.clubs[club].players.first {
            (ledger.contracts[$0.id]?.years ?? 0) >= 3 && career.extensionStatus(for: $0.id) == .open
        })
        let left = try XCTUnwrap(ledger.contracts[player.id]?.years)
        let terms = try Deal(annual: 900, years: 2, guaranteed: 900, shape: .even)
        let outlook = try career.contractOutlook(for: player, club: club, deal: terms, extending: true)
        XCTAssertEqual(outlook.seasons.map(\.year), [career.personnelYear + left, career.personnelYear + left + 1])
    }

    func testADraftedPlayerWaitsThreeSeasonsAndAnUndraftedPlayerTwo() throws {
        var career = Career(seed: 64513)
        let club = career.openings[0]
        try career.acceptJob(club)
        career.staffOffice?.secureJob = true
        while !career.seasonEnded { try career.advanceWeek() }
        try career.openRetention()
        try career.openFreeAgency()
        try career.beginDraft()
        try finishDraft(&career)
        let board = try XCTUnwrap(career.draft)
        let ledger = try XCTUnwrap(career.market)
        let drafted = Set(board.selected.filter { $0.teamID == club && $0.draftSlot != nil }.map(\.id))
        let picks = career.clubs[club].players.filter { drafted.contains($0.id) }
        XCTAssertFalse(picks.isEmpty)
        for pick in picks {
            XCTAssertEqual(career.extensionStatus(for: pick.id), .closed(.rookieContract(until: board.year + 3)), pick.name)
            XCTAssertFalse(career.canExtend(pick.id))
            let terms = try Deal(annual: 5_000, years: 3, guaranteed: 15_000, shape: .even)
            XCTAssertThrowsError(try career.offerExtension(pick.id, deal: terms)) { XCTAssertEqual($0 as? DealError, .notEligible) }
        }
        // The wait holds once the class is filed with its first season, and for rivals' picks too.
        try career.completeCampRoster(for: club)
        try career.startNextSeason()
        for pick in picks where career.clubs[club].players.contains(where: { $0.id == pick.id }) {
            XCTAssertEqual(career.extensionStatus(for: pick.id), .closed(.rookieContract(until: board.year + 3)), pick.name)
        }
        let rivalPicks = board.selected.filter { $0.teamID != club && $0.draftSlot != nil }.prefix(20)
        for prospect in rivalPicks {
            guard let current = career.market?.contracts[prospect.id] else { continue }
            XCTAssertEqual(career.rookieExtensionYear(for: prospect.id, current: current), board.year + 3)
        }
        _ = ledger
    }

    func testRookieExtensionEligibilityReadsFiledAndInlineProspects() throws {
        var career = Career(seed: 64513)
        try career.acceptJob(try XCTUnwrap(career.openings.first))
        let board = try XCTUnwrap(career.draft)
        let prospect = try XCTUnwrap(board.board.first { $0.draftSlot == nil })
        let terms = try Deal(annual: 750, years: 2, guaranteed: 750, shape: .even)
        let onBoardYear = prospect.collegeClassYear ?? prospect.selectionProjection?.year ?? board.year
        let archivedYear = onBoardYear - 2
        var archived = prospect
        archived.collegeClassYear = archivedYear
        career.draftArchive = [archived.id: archived]
        XCTAssertEqual(career.rookieExtensionYear(for: archived.id, current: terms), archivedYear + 2)

        career.draftArchive = nil
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        career.prospectArchive.filed[archived.id] = try FiledDraftProspect(archived, using: encoder)
        XCTAssertNil(career.prospectArchive.live?[archived.id])
        XCTAssertEqual(career.rookieExtensionYear(for: archived.id, current: terms), archivedYear + 2)

        archived.draftSlot = 40
        career.prospectArchive.filed[archived.id] = try FiledDraftProspect(archived, using: encoder)
        XCTAssertEqual(career.rookieExtensionYear(for: archived.id, current: terms), archivedYear + 3)

        career.prospectArchive.filed[archived.id] = nil
        XCTAssertEqual(career.rookieExtensionYear(for: archived.id, current: terms), onBoardYear + 2)
    }
}
