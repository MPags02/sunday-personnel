import XCTest
@testable import PersonnelCore

final class CompensatoryPickTests: XCTestCase {
    private func agent(_ id: Int, round: Int?, points: Int, from former: Int = 0, to club: Int = 1) -> CompensatoryFreeAgent {
        CompensatoryFreeAgent(playerID: id, name: "Player \(id)", position: .wr, formerClub: former, newClub: club, annual: 5_000,
                              salaryPoints: points, snapPoints: 0, honorPoints: 0, percentile: 0.5, round: round)
    }

    func testSigningsCancelLossesInAppendixOrder() {
        // A round 5 signing cancels the round 5 loss and leaves the round 3 and round 6 losses (the league's example).
        var result = CompensatoryFormula.net(lost: [agent(1, round: 3, points: 1_700), agent(2, round: 5, points: 1_500), agent(3, round: 6, points: 1_400)],
                                             gained: [agent(4, round: 5, points: 1_520)])
        XCTAssertEqual(result.picks.map(\.round), [3, 6])
        XCTAssertFalse(result.netValue)
        // With no loss in its round, a signing cancels the most valuable lower loss before any higher one.
        result = CompensatoryFormula.net(lost: [agent(1, round: 3, points: 1_700), agent(2, round: 6, points: 1_400), agent(3, round: 7, points: 1_300)],
                                         gained: [agent(4, round: 5, points: 1_500)])
        XCTAssertEqual(result.picks.map(\.round), [3, 7])
        // Only when every loss is worth more does a signing cancel a higher one.
        result = CompensatoryFormula.net(lost: [agent(1, round: 3, points: 1_700), agent(2, round: 4, points: 1_600)],
                                         gained: [agent(4, round: 7, points: 1_200)])
        XCTAssertEqual(result.picks.map(\.round), [3])
        // A player outside the top 35 percent neither earns a pick nor cancels one.
        result = CompensatoryFormula.net(lost: [agent(1, round: 4, points: 1_600), agent(2, round: nil, points: 600)],
                                         gained: [agent(4, round: nil, points: 700)])
        XCTAssertEqual(result.picks.map(\.round), [4])
        // Equal counts earn nothing unless the losses are worth 300 more points, which brings a round 7 net value pick.
        result = CompensatoryFormula.net(lost: [agent(1, round: 3, points: 1_700)], gained: [agent(4, round: 7, points: 1_300)])
        XCTAssertTrue(result.picks.isEmpty)
        XCTAssertTrue(result.netValue)
        result = CompensatoryFormula.net(lost: [agent(1, round: 6, points: 1_400)], gained: [agent(4, round: 7, points: 1_300)])
        XCTAssertFalse(result.netValue)
    }

    func testAwardsKeepFourPerClubAndThirtyTwoInTheLeague() {
        let losses = zip(0..<6, [3, 3, 4, 5, 6, 7]).map { agent(10 + $0, round: $1, points: 1_800 - $0 * 50) }
        let order = Array((0..<32).reversed())
        let awards = CompensatoryFormula.awards(lost: [0: losses], gained: [:], clubs: 32, draftOrder: order)
        XCTAssertEqual(awards.count, 32)
        let regular = awards.filter { $0.kind == .regular }
        XCTAssertEqual(regular.count, 4)
        XCTAssertEqual(regular.compactMap(\.playerID), [10, 11, 12, 13], "The club keeps its four most valuable losses.")
        let supplemental = awards.filter { $0.kind == .supplemental }
        XCTAssertEqual(supplemental.count, 28)
        XCTAssertTrue(supplemental.allSatisfy { $0.round == 7 })
        XCTAssertEqual(supplemental.first?.club, order.first, "Supplemental picks follow the draft order.")
        for round in 3...7 {
            let places = awards.filter { $0.round == round }.map(\.order)
            XCTAssertEqual(places, Array(1...max(1, places.count)).prefix(places.count).map { $0 })
        }
    }

    func testSecondDraftCarriesTradeableCompensatoryPicksAtRoundEnds() throws {
        var career = Career(seed: 41827)
        let user = career.openings[0]
        try career.acceptJob(user)
        career.staffOffice?.secureJob = true
        for _ in 1...22 { try career.advanceWeek() }
        XCTAssertNil(career.draft?.compensatoryAwards, "The first spring has no recorded free agents.")
        try career.openRetention()
        try career.openFreeAgency()
        let ledger = try XCTUnwrap(career.market?.compensatory)
        XCTAssertEqual(ledger.year, career.year + 1)
        XCTAssertFalse(ledger.departures.isEmpty)
        try career.resolveMarketRound()
        XCTAssertFalse(try XCTUnwrap(career.market?.compensatory).signings.isEmpty)
        XCTAssertTrue(career.clubs.indices.contains { !career.compensatoryReport(for: $0, named: \.name).isEmpty })
        try career.beginDraft()
        while career.market?.phase == .draft {
            let board = try XCTUnwrap(career.draft)
            let player = try XCTUnwrap(board.board.filter { $0.teamID == nil }.min { ($0.publicRank ?? 999) < ($1.publicRank ?? 999) })
            try career.chooseProspect(player.id)
        }
        try career.completeCampRoster(for: user)
        try career.startNextSeason()
        for _ in 1...22 { try career.advanceWeek() }

        let office = try XCTUnwrap(career.draft)
        let awards = try XCTUnwrap(office.compensatoryAwards)
        XCTAssertEqual(awards.count, CompensatoryFormula.leagueTotal)
        XCTAssertTrue(awards.allSatisfy { (3...7).contains($0.round) })
        XCTAssertTrue(Dictionary(grouping: awards.filter { $0.kind != .supplemental }, by: \.club).values.allSatisfy { $0.count <= 4 })
        let rights = (career.pickRights ?? []).filter { $0.year == office.year }
        XCTAssertEqual(rights.filter { $0.compensatory != nil }.count, awards.count)
        XCTAssertEqual(Set(rights.map(\.id)).count, rights.count)
        // Every right in this draft has its own settled slot, and the slots run without a gap.
        let slots = rights.compactMap { career.knownDraftSlot($0)?.slot }
        XCTAssertEqual(slots.count, rights.count)
        XCTAssertEqual(Set(slots), Set(1...(224 + awards.count)))
        var rounds: [Int: [CompensatoryPickKind: Int]] = [:]
        for award in awards { rounds[award.round, default: [:]][award.kind, default: 0] += 1 }
        print("Compensatory picks by round:", rounds.keys.sorted().map { "R\($0) \(rounds[$0]!.map { "\($0.key.rawValue) \($0.value)" }.sorted())" },
              "clubs:", Set(awards.map(\.club)).count)

        // The awarded club sees why, and a compensatory pick trades like any other.
        let pick = try XCTUnwrap(rights.first { $0.compensatory != nil })
        XCTAssertTrue(career.compensatoryReport(for: pick.owner, named: \.name).contains { $0.hasPrefix("\(office.year) draft · R\(pick.round)") })
        XCTAssertTrue(career.availablePicks(pick.owner).contains { $0.id == pick.id })
        XCTAssertGreaterThan(career.expectedPickValue(pick), 0)
        XCTAssertTrue(career.pickLabel(pick).contains("comp"))

        let saved = try JSONDecoder().decode(Career.self, from: JSONEncoder().encode(career))
        XCTAssertEqual(saved.draft?.compensatoryAwards, awards)
        XCTAssertEqual(saved.pickRights, career.pickRights)

        try career.openRetention()
        try career.openFreeAgency()
        try career.resolveMarketRound()
        try career.beginDraft()
        let order = try XCTUnwrap(career.draft?.order)
        XCTAssertEqual(order.count, 224 + awards.count)
        for round in 1...7 {
            let inRound = order.filter { $0.round == round }
            let compensatory = inRound.filter { $0.compensatory != nil }
            XCTAssertEqual(Array(inRound.suffix(compensatory.count)), compensatory, "Compensatory picks close round \(round).")
            XCTAssertEqual(compensatory.map { $0.compensatory! }, Array(1...max(1, compensatory.count)).prefix(compensatory.count).map { $0 })
        }
    }
}
