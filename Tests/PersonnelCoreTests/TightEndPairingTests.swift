import XCTest
@testable import PersonnelCore

/// Rivals build the tight end room as a pair: the second end is the one who best fills the job beside the lead (#305).
final class TightEndPairingTests: XCTestCase {
    /// A lead receiving end, a second receiving end who grades higher overall, and a lower-graded in-line blocker.
    private func trio(from template: Athlete) -> (lead: Athlete, receiver: Athlete, blocker: Athlete) {
        var lead = template, receiver = template, blocker = template
        lead.id = 72_001; receiver.id = 72_002; blocker.id = 72_003
        lead.weeksOut = 0; receiver.weeksOut = 0; blocker.weeksOut = 0
        lead.skills = Skills(power: 58, speed: 86, technique: 76, awareness: 74, hands: 88, stamina: 70)
        receiver.skills = Skills(power: 56, speed: 80, technique: 72, awareness: 70, hands: 82, stamina: 70)
        blocker.skills = Skills(power: 90, speed: 62, technique: 80, awareness: 70, hands: 62, stamina: 70)
        return (lead, receiver, blocker)
    }

    private func rivalWithTrio(seed: UInt64) throws -> (game: Career, club: Int, ends: (lead: Athlete, receiver: Athlete, blocker: Athlete)) {
        var game = Career(seed: seed)
        let user = game.openings[0]
        try game.acceptJob(user)
        let club = (user + 1) % game.clubs.count
        game.clubs[club].plan.offense = .spread
        game.clubs[club].plan.extraProtection = nil
        let ends = trio(from: try XCTUnwrap(game.clubs[club].depth(at: .te).first))
        game.clubs[club].players.removeAll { $0.position == .te }
        game.clubs[club].players += [ends.blocker, ends.receiver, ends.lead]
        // The club had all three last season, so it reads them exactly (#237).
        let target = game.market?.phase == .season ? game.year - 1 : game.year
        game.market?.lastRosterSeason = FiledRosterSeason(year: target, complete: false,
                                                          playersByClub: [club: [ends.lead.id, ends.receiver.id, ends.blocker.id]])
        return (game, club, ends)
    }

    func testPartnerJobIsTheOneTheLeadDoesNotFill() throws {
        let ends = trio(from: try XCTUnwrap(Career(seed: 27).clubs[0].depth(at: .te).first))
        XCTAssertEqual(TightEndPair.partnerRole(beside: ends.lead, read: ends.lead.skills).name, TightEndPair.inline.name)
        XCTAssertEqual(TightEndPair.partnerRole(beside: ends.blocker, read: ends.blocker.skills).name, TightEndPair.receiving.name)
    }

    func testRivalNamesTheBlockerSecondBesideAReceivingLead() throws {
        var (game, club, ends) = try rivalWithTrio(seed: 27)
        XCTAssertEqual(PlayerRole.preferred(at: .te, in: game.clubs[club].plan).name, TightEndPair.receiving.name)
        // The second receiver is the better player for the scheme's own job. Only the pairing puts the blocker ahead of him.
        let preferred = TightEndPair.receiving
        func fit(_ role: PlayerRole, _ p: Athlete) -> Int {
            role.estimate(p, baseline: game.staffGrade(of: p, for: club), read: game.staffSkills(of: p, for: club))
        }
        XCTAssertGreaterThan(fit(preferred, ends.receiver), fit(preferred, ends.blocker))
        XCTAssertGreaterThan(fit(TightEndPair.inline, ends.blocker), fit(TightEndPair.inline, ends.receiver))
        var team = game.clubs[club]
        _ = game.setRivalOpeningDepth(&team, previousSeason: [:])
        XCTAssertEqual(team.depth(at: .te).map(\.id), [ends.lead.id, ends.blocker.id, ends.receiver.id])

        // With only two healthy ends there is no choice to make.
        game.clubs[club].players.removeAll { $0.id == ends.blocker.id }
        team = game.clubs[club]
        _ = game.setRivalOpeningDepth(&team, previousSeason: [:])
        XCTAssertEqual(team.depth(at: .te).map(\.id), [ends.lead.id, ends.receiver.id])
    }

    func testRivalCampKeepsThePartnerSecond() throws {
        let (game, club, ends) = try rivalWithTrio(seed: 27)
        let team = game.clubs[club]
        let reads = Dictionary(uniqueKeysWithValues: team.players.map { ($0.id, game.staffSkills(of: $0, for: club)) })
        let grades = Dictionary(uniqueKeysWithValues: team.players.map { ($0.id, game.staffGrade(of: $0, for: club)) })
        let plain = try CampDepth(club: team, film: [:], protected: [], reads: reads, assessments: grades)
        let paired = try CampDepth(club: team, film: [:], protected: [], reads: reads, assessments: grades, pairsTightEnds: true)
        XCTAssertEqual(plain.order[.te]?.map(\.id), [ends.lead.id, ends.receiver.id, ends.blocker.id])
        XCTAssertEqual(paired.order[.te]?.map(\.id), [ends.lead.id, ends.blocker.id, ends.receiver.id])
        // A protected (GM-kept) end is never reordered around.
        let protected = try CampDepth(club: team, film: [:], protected: [ends.receiver.id], reads: reads, assessments: grades,
                                      pairsTightEnds: true)
        XCTAssertEqual(protected.order[.te]?.first?.id, ends.receiver.id)
    }

    func testDraftValueRewardsOnlyAnUpgradeAtThePartnerJob() throws {
        var (game, club, ends) = try rivalWithTrio(seed: 27)
        let pairing = try XCTUnwrap(game.tightEndPairing(for: game.clubs[club], room: game.clubs[club].depth(at: .te)))
        XCTAssertEqual(pairing.lead, ends.lead.id)
        XCTAssertEqual(pairing.partner.name, TightEndPair.inline.name)
        XCTAssertLessThanOrEqual(pairing.draftValue(fit: pairing.current), 0)
        XCTAssertGreaterThan(pairing.draftValue(fit: pairing.current + 15), pairing.draftValue(fit: pairing.current + 5))

        // Without the blocker the partner job is weaker filled, so the same prospect is worth more.
        game.clubs[club].players.removeAll { $0.id == ends.blocker.id }
        let thin = try XCTUnwrap(game.tightEndPairing(for: game.clubs[club], room: game.clubs[club].depth(at: .te)))
        XCTAssertLessThan(thin.current, pairing.current)
        XCTAssertGreaterThan(thin.draftValue(fit: pairing.current + 5), pairing.draftValue(fit: pairing.current + 5))
        XCTAssertLessThan(thin.current, 72, "The receiver is a weak in-line blocker.")
        XCTAssertGreaterThan(thin.draftValue(fit: thin.current + 15), 0)
    }
}
