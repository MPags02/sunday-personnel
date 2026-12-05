import Foundation
import XCTest
@testable import PersonnelCore

final class CampRecruitmentTests: XCTestCase {
    private func camp() throws -> (Career, [Athlete], Athlete) {
        var game = Career(seed: 33_801)
        try game.acceptJob(game.openings[0])
        var board = try XCTUnwrap(game.draft)
        let positions: [Position] = [.ot, .lb, .wr]
        var prospects = try positions.map { position in try XCTUnwrap(board.board.first { $0.athlete.position == position }) }
        for index in prospects.indices {
            let grade = Double(80 + index)
            prospects[index].athlete.skills = Skills(power: grade, speed: grade, technique: grade, awareness: grade, hands: grade, stamina: grade)
        }
        let veterans = try XCTUnwrap(game.market?.freeAgents.first)
        board.board = prospects
        game.draft = board
        game.market?.phase = .camp
        game.market?.round = 7
        game.market?.freeAgents = prospects.map(\.athlete) + [veterans]
        return (game, prospects.map(\.athlete), veterans)
    }

    func testRivalsBringAVeteranToCampWhoWouldWinALastRosterPlace() throws {
        var (game, _, _) = try camp()
        // A healthy veteran at a deep position, good enough to beat the man holding any club's last place there (#410).
        let prospects = Set(game.draft?.board.map(\.id) ?? [])
        var veteran = try XCTUnwrap(game.clubs.first { $0.id != game.userClub }?.players.first { $0.position == .wr && !prospects.contains($0.id) })
        veteran.age = 28
        veteran.weeksOut = 0
        veteran.skills = Skills(power: 82, speed: 82, technique: 82, awareness: 82, hands: 82, stamina: 82)
        for index in game.clubs.indices { game.clubs[index].players.removeAll { $0.id == veteran.id } }
        game.market?.contracts[veteran.id] = nil
        game.market?.freeAgents.removeAll { $0.id == veteran.id }
        game.market?.freeAgents.append(veteran)
        try game.settleCampRecruitment(before: 1)
        let signing = try XCTUnwrap(game.market?.signings?[veteran.id], "no club brought the veteran to camp")
        XCTAssertNotEqual(signing.club, game.userClub)
        let deal = try XCTUnwrap(game.market?.contracts[veteran.id])
        // He comes to compete: one season, little guaranteed.
        XCTAssertEqual(deal.years, 1)
        XCTAssertLessThanOrEqual(deal.guaranteed, deal.originalAnnual / 10)
        XCTAssertTrue(game.clubs[signing.club].players.contains { $0.id == veteran.id })
    }

    func testNormalUserBidCanWinAContestedCampContractBeforeTheFirstExhibition() throws {
        var (game, rookies, _) = try camp()
        let user = try XCTUnwrap(game.userClub), rookie = rookies[0]
        XCTAssertTrue(rookies.allSatisfy { game.market?.contracts[$0.id] == nil })
        for p in game.clubs[user].players { game.market?.contracts[p.id] = nil }
        let deal = try Deal(annual: 1_500, years: 3, guaranteed: 1_500, shape: .even)
        try game.makeOffer(to: rookie.id, deal: deal)
        XCTAssertFalse(game.clubs[user].players.contains { $0.id == rookie.id })
        try game.settleCampRecruitment(before: 1)
        let signing = try XCTUnwrap(game.market?.signings?[rookie.id])
        XCTAssertEqual(signing.club, user)
        XCTAssertGreaterThan(signing.bidders, 1)
        XCTAssertEqual(game.market?.contracts[rookie.id], deal)
        XCTAssertEqual(game.clubs[user].players.filter { $0.id == rookie.id }.count, 1)
        XCTAssertFalse(game.market!.freeAgents.contains { $0.id == rookie.id })
        XCTAssertEqual(game.draft?.recruitedForExhibition, 1)
        // Loading or revisiting a completed recruiting window cannot sign a player twice.
        let reopened = try JSONDecoder().decode(Career.self, from: JSONEncoder().encode(game))
        game = reopened
        try game.settleCampRecruitment(before: 1)
        XCTAssertEqual(game, reopened)
    }

    func testFirstRookieScaleEndsAfterSigningAndSurvivesWaiverRelease() throws {
        var (game, rookies, veteran) = try camp()
        let user = try XCTUnwrap(game.userClub), rookie = rookies[0]
        let opening = try XCTUnwrap(game.evaluation(of: rookie, for: user).undraftedOffer)
        XCTAssertEqual(opening.originalAnnual, RookieScale.undraftedAnnual)
        XCTAssertEqual(opening.years, 3)
        XCTAssertTrue((0...250).contains(opening.guaranteed))
        XCTAssertNil(game.evaluation(of: veteran, for: user).undraftedOffer)
        XCTAssertEqual(game.campRecruitingNotice, "Rival bids before exhibition 1")
        for p in game.clubs[user].players { game.market?.contracts[p.id] = nil }
        let expiredTerms = try Deal(annual: 750, years: 1, guaranteed: 0, shape: .even)
        XCTAssertThrowsError(try game.makeOffer(to: rookie.id, deal: expiredTerms)) { XCTAssertEqual($0 as? DealError, .rookieTerm) }
        XCTAssertThrowsError(try game.contractOutlook(for: rookie, club: user, deal: expiredTerms, extending: false))
        game.market?.offers = [MarketOffer(playerID: rookie.id, clubID: user, deal: expiredTerms)]
        game = try JSONDecoder().decode(Career.self, from: JSONEncoder().encode(game))
        XCTAssertEqual(game.initialRookieTerm(for: rookie, club: user), 1)
        try game.makeOffer(to: rookie.id, deal: expiredTerms)
        game.withdrawOffer(to: rookie.id)
        XCTAssertEqual(game.initialRookieTerm(for: rookie, club: user), 3)
        let terms = try Deal(annual: 1_500, years: 3, guaranteed: 1_500, shape: .even)
        try game.makeOffer(to: rookie.id, deal: terms)
        try game.settleCampRecruitment(before: 1)
        XCTAssertEqual(game.market?.signings?[rookie.id]?.club, user)
        // A rival may bring the veteran to camp (#410); the GM's rookie bid never signs him.
        XCTAssertNotEqual(game.market?.signings?[veteran.id]?.club, user)
        XCTAssertEqual(game.campRecruitingNotice, "Rival bids before exhibition 2")
        XCTAssertNil(game.evaluation(of: rookie, for: user).undraftedOffer)
        try game.release(rookie.id)
        XCTAssertTrue(game.market!.reserves!.waivers.contains { $0.id == rookie.id })
        XCTAssertNil(game.evaluation(of: rookie, for: user).undraftedOffer)
        // Once waivers clear, an old signing report still distinguishes him from a first-time camp prospect.
        game.market?.reserves?.waivers.removeAll { $0.id == rookie.id }
        game.market?.freeAgents.append(rookie)
        XCTAssertNil(game.evaluation(of: rookie, for: user).undraftedOffer)
    }

    func testUnsignedCurrentClassRetainsRookieTermsInSeasonAndPriorClassesDoNot() throws {
        var (game, rookies, veteran) = try camp()
        let user = try XCTUnwrap(game.userClub), player = rookies[0]
        var college = try XCTUnwrap(game.draft?.board.first { $0.id == player.id })
        college.collegeClassYear = game.year
        game.draftArchive = [player.id: college]
        game.market?.phase = .season
        XCTAssertEqual(game.evaluation(of: player, for: user).undraftedOffer?.years, 3)
        XCTAssertEqual(game.initialRookieTerm(for: player, club: user), 3)
        XCTAssertNil(game.initialRookieTerm(for: veteran, club: user))
        let short = try Deal(annual: 750, years: 1, guaranteed: 0, shape: .even)
        XCTAssertThrowsError(try game.makeOffer(to: player.id, deal: short)) { XCTAssertEqual($0 as? DealError, .rookieTerm) }
        college.collegeClassYear = game.year - 1
        game.draftArchive = [player.id: college]
        XCTAssertNil(game.initialRookieTerm(for: player, club: user))
    }

    func testFundedCampInvitationOutranksPracticeAndAFringePromotionKeepsFirstContractAndPay() throws {
        var (game, prospects, _) = try camp()
        let user = try XCTUnwrap(game.userClub), rival = (user + 1) % game.clubs.count
        var file = try XCTUnwrap(game.draft?.board.first { $0.id == prospects[0].id })
        // Far enough apart that no club's read of the two can reverse their order.
        file.athlete.skills = Skills(power: 58, speed: 58, technique: 58, awareness: 58, hands: 58, stamina: 58)
        let rookie = file.athlete
        var fallback = file
        fallback.athlete.id += 100_000
        fallback.athlete.name = "Camp fallback"
        fallback.athlete.skills = Skills(power: 42, speed: 42, technique: 42, awareness: 42, hands: 42, stamina: 42)
        game.draft?.board = [file, fallback]
        game.market?.freeAgents = [rookie, fallback.athlete]
        game.clubs[rival].players.removeAll { $0.position == rookie.position }
        for club in game.clubs {
            for p in club.players { game.market?.contracts[p.id] = nil }
            if club.id != user && club.id != rival { game.market?.dead[club.id] = [LeagueMarket.standardCap] }
        }
        game.market?.dead[rival] = []
        XCTAssertTrue(game.fundedCampInterest().contains(rookie.id))
        XCTAssertFalse(game.practiceRecruitment(for: user).available.contains { $0.id == rookie.id })
        let before = game
        XCTAssertThrowsError(try game.signPracticePlayer(rookie.id)) { XCTAssertEqual($0 as? DealError, .activeOffer) }
        XCTAssertEqual(game, before)
        XCTAssertTrue(game.practiceRecruitment(for: user).waiting.contains(fallback.id))
        var invited = game
        try invited.resolveMarketRound()
        XCTAssertEqual(invited.market?.signings?[rookie.id]?.club, rival)
        XCTAssertNil(invited.market?.signings?[fallback.id])
        XCTAssertTrue(invited.practiceRecruitment(for: user).available.contains { $0.id == fallback.id })
        try invited.signPracticePlayer(fallback.id)

        // The same rival still wants a tackle but cannot cover year two of a rookie deal.
        game.market?.dead[rival] = [0, LeagueMarket.standardCap]
        XCTAssertFalse(game.fundedCampInterest().contains(rookie.id))
        XCTAssertTrue(game.practiceRecruitment(for: user).available.contains { $0.id == rookie.id })
        try game.signPracticePlayer(rookie.id)
        try game.releasePracticePlayer(rookie.id)
        XCTAssertEqual(game.initialRookieTerm(for: rookie, club: user), 3)
        try game.signPracticePlayer(rookie.id)
        game = try JSONDecoder().decode(Career.self, from: JSONEncoder().encode(game))
        game.market?.phase = .season
        game.clubs[user].players.removeLast()
        for week in 1...8 { game.market?.payDevelopmentalWeek(week, clubs: game.clubs) }
        game.week = 9
        let payingClub = game.market?.developmentalPayEarned?[user]
        XCTAssertEqual(payingClub, 100)
        XCTAssertEqual(game.practicePromotionCharge(rookie.id), 292)
        XCTAssertTrue(game.practicePromotionLabel(rookie.id).contains("3 yr"))
        var tight = game
        tight.market?.dead[user] = [0, LeagueMarket.standardCap]
        let unchanged = tight
        XCTAssertThrowsError(try tight.activateReserve(rookie.id)) { XCTAssertEqual($0 as? DealError, .overCap) }
        XCTAssertEqual(tight, unchanged)
        try game.activateReserve(rookie.id)
        XCTAssertEqual(game.market?.contracts[rookie.id]?.salaries, [417, 750, 750])
        XCTAssertEqual(game.market?.contracts[rookie.id]?.shape, .even)
        XCTAssertEqual(game.market?.contracts[rookie.id]?.guaranteed, 42)
        XCTAssertEqual(game.market?.developmentalPayEarned?[user], payingClub)
    }

    func testRivalsRecruitBeforeGamesWithoutTakingAClubOrVeteranDecisionFromTheGM() throws {
        var (game, rookies, veteran) = try camp()
        let user = try XCTUnwrap(game.userClub)
        let order = game.clubs[user].players.map(\.id)
        let terms = try Deal(annual: 800, years: 1, guaranteed: 100, shape: .even)
        try game.makeOffer(to: veteran.id, deal: terms)
        let held = game.market?.offers
        var fast = game
        try game.playPreseason()
        XCTAssertEqual(game.clubs[user].players.map(\.id), order)
        XCTAssertEqual(game.market?.offers, held)
        XCTAssertTrue(rookies.contains { game.market?.signings?[$0.id] != nil })
        game = try JSONDecoder().decode(Career.self, from: JSONEncoder().encode(game))
        try game.playPreseason()
        try game.playPreseason()
        try fast.finishPreseason()
        XCTAssertEqual(game.market?.offers, held)
        XCTAssertEqual(game.draft?.recruitedForExhibition, 3)
        XCTAssertEqual(game.clubs, fast.clubs)
        XCTAssertEqual(game.market, fast.market)
        XCTAssertEqual(game.preseasonStatistics, fast.preseasonStatistics)
        XCTAssertTrue(rookies.contains { (game.preseasonStatistics?[$0.id]?.snaps ?? 0) > 0 })
    }
}
