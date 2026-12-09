import XCTest
@testable import PersonnelCore

/// Free agents take offers during the draft (#547). The offer is answered when the GM asks, rivals shop for
/// themselves only after the draft, and an offer left open settles with the draft's last pick.
final class DraftWeekSigningTests: XCTestCase {
    /// The GM takes the best prospect by public rank at each of his turns until the draft ends.
    private func finishDraft(_ career: inout Career) throws {
        while career.market?.phase == .draft {
            let board = try XCTUnwrap(career.draft)
            let prospect = try XCTUnwrap(board.board.filter { $0.teamID == nil }.min { ($0.publicRank ?? 999) < ($1.publicRank ?? 999) })
            try career.chooseProspect(prospect.id)
        }
    }

    private func careerInDraft(seed: UInt64) throws -> (Career, Int) {
        var career = Career(seed: seed)
        let club = career.openings[0]
        try career.acceptJob(club)
        career.staffOffice?.secureJob = true
        while !career.seasonEnded { try career.advanceWeek() }
        try career.openRetention()
        try career.openFreeAgency()
        try career.beginDraft()
        return (career, club)
    }

    /// Veterans the GM can afford at their agent's price, best staff read first.
    private func targets(in career: Career, club: Int) throws -> [(player: Athlete, terms: Deal)] {
        let ledger = try XCTUnwrap(career.market)
        return career.freeAgentsByStaffGrade(for: club).prefix(120).compactMap { player in
            guard career.initialRookieTerm(for: player, club: club) == nil, player.weeksOut == 0 else { return nil }
            let agent = career.agentEvaluation(of: player, for: club)
            guard agent.estimate >= 1_000, let terms = try? Deal(annual: agent.estimate, years: 1, guaranteed: agent.estimate, shape: .even),
                  (try? career.contractOutlook(for: player, club: club, deal: terms, extending: false))?.fitsCap == true,
                  ledger.freeAgents.contains(where: { $0.id == player.id }) else { return nil }
            return (player, terms)
        }
    }

    func testAnOfferDuringTheDraftIsAnsweredAtOnceAndRivalsLeaveTheRestOfThePoolAlone() throws {
        var answered = 0, signedByGM = 0
        for seed: UInt64 in [64511, 64512, 64513] {
            let (career, club) = try careerInDraft(seed: seed)
            guard career.market?.phase == .draft else { continue }
            XCTAssertEqual(career.market?.takesOffers, true)
            for target in try targets(in: career, club: club).prefix(4) {
                var trial = career
                let before = try XCTUnwrap(trial.market)
                try trial.makeOffer(to: target.player.id, deal: target.terms)
                try trial.resolveMarketRound()
                let after = try XCTUnwrap(trial.market)
                XCTAssertEqual(after.phase, .draft)
                XCTAssertTrue(after.offers.isEmpty)
                let answer = try XCTUnwrap(trial.offerAnswer(for: target.player.id), target.player.name)
                XCTAssertEqual(answer.phase, .draft)
                XCTAssertEqual(trial.latestOfferAnswers.map(\.id), [target.player.id])
                answered += 1
                // Nobody but the player he bid on leaves the pool.
                let gone = Set(before.freeAgents.map(\.id)).subtracting(after.freeAgents.map(\.id))
                XCTAssertTrue(gone.isSubset(of: [target.player.id]))
                if trial.clubs[club].players.contains(where: { $0.id == target.player.id }) {
                    signedByGM += 1
                    XCTAssertEqual(answer.verdict, .yes)
                    XCTAssertEqual(after.contracts[target.player.id]?.years, target.terms.years)
                    // The draft goes on with the veteran on the roster.
                    try finishDraft(&trial)
                    XCTAssertEqual(trial.market?.phase, .camp)
                    XCTAssertTrue(trial.clubs[club].players.contains { $0.id == target.player.id })
                }
            }
        }
        XCTAssertGreaterThanOrEqual(answered, 6)
        XCTAssertGreaterThanOrEqual(signedByGM, 2)
    }

    func testAnOfferLeftOpenSettlesWithTheLastPick() throws {
        var settled = 0
        for seed: UInt64 in [64511, 64512] {
            let (career, club) = try careerInDraft(seed: seed)
            guard career.market?.phase == .draft, let target = try targets(in: career, club: club).first else { continue }
            var trial = career
            try trial.makeOffer(to: target.player.id, deal: target.terms)
            try finishDraft(&trial)
            XCTAssertEqual(trial.market?.offers.isEmpty, true)
            let answer = try XCTUnwrap(trial.offerAnswer(for: target.player.id))
            XCTAssertEqual(answer.phase, .draft)
            settled += 1
        }
        XCTAssertGreaterThanOrEqual(settled, 1)
    }

    func testADraftWithoutOffersIsUnchanged() throws {
        let (career, _) = try careerInDraft(seed: 64514)
        guard career.market?.phase == .draft else { return }
        var quiet = career, asked = career
        // Asking for answers with no offers out does nothing, so the draft runs on the same draws.
        try asked.resolveMarketRound()
        try finishDraft(&quiet)
        try finishDraft(&asked)
        XCTAssertEqual(quiet.draft?.selected.map(\.id), asked.draft?.selected.map(\.id))
        XCTAssertEqual(quiet.market?.freeAgents.map(\.id), asked.market?.freeAgents.map(\.id))
    }

    func testOffersStayClosedInTheReviewAndRetention() throws {
        var career = Career(seed: 64515)
        let club = career.openings[0]
        try career.acceptJob(club)
        career.staffOffice?.secureJob = true
        while !career.seasonEnded { try career.advanceWeek() }
        XCTAssertEqual(career.market?.takesOffers, false)
        try career.openRetention()
        XCTAssertEqual(career.market?.takesOffers, false)
        if let agent = career.market?.freeAgents.first {
            let terms = try Deal(annual: 1_000, years: 1, guaranteed: 1_000, shape: .even)
            XCTAssertThrowsError(try career.makeOffer(to: agent.id, deal: terms)) { XCTAssertEqual($0 as? DealError, .wrongPhase) }
        }
    }
}
