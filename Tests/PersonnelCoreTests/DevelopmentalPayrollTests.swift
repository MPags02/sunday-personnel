import Foundation
import XCTest
@testable import PersonnelCore

final class DevelopmentalPayrollTests: XCTestCase {
    private func opening() throws -> (Career, Athlete, Int) {
        var game = Career(seed: 33801)
        let club = game.openings[0]
        try game.acceptJob(club)
        let player = try XCTUnwrap(game.market?.freeAgents.first { $0.age <= 25 && $0.grade < 65 })
        let spare = try XCTUnwrap(game.clubs[club].players.last)
        try game.release(spare.id)
        for p in game.clubs[club].players { game.market?.contracts[p.id] = nil }
        try game.signPracticePlayer(player.id)
        return (game, player, club)
    }

    func testPracticeWagesStayWithPayingClubAcrossPromotionAndClaim() throws {
        var (game, player, club) = try opening()
        XCTAssertEqual(game.market?.contracts[player.id]?.current, 225)
        let cap = game.market!.committed(game.clubs[club])
        for week in 1...8 { game.market?.payDevelopmentalWeek(week, clubs: game.clubs) }
        game.week = 9
        XCTAssertEqual(game.market?.developmentalPayEarned?[club], 100)
        XCTAssertEqual(game.market?.contracts[player.id]?.current, 125)
        XCTAssertEqual(game.market!.committed(game.clubs[club]), cap)
        XCTAssertEqual(game.practicePromotionCharge(player.id), 292)

        var tight = game
        let originalDebt = tight.market!.dead[club]?.first ?? 0
        let cappedDebt = originalDebt + tight.market!.cap - cap - 291
        tight.market?.dead[club] = [cappedDebt]
        let unchanged = tight
        XCTAssertThrowsError(try tight.activateReserve(player.id)) { XCTAssertEqual($0 as? DealError, .overCap) }
        XCTAssertEqual(tight, unchanged)

        try game.activateReserve(player.id)
        XCTAssertEqual(game.market?.contracts[player.id]?.originalAnnual, 750)
        XCTAssertEqual(game.market?.contracts[player.id]?.current, 417)
        XCTAssertEqual(game.market!.committed(game.clubs[club]), cap + 292)
        game.market?.payDevelopmentalWeek(9, clubs: game.clubs)
        game.week = 10
        game.market?.newsWeek = 10
        XCTAssertThrowsError(try game.releasePracticePlayer(player.id))
        try game.release(player.id)
        let waiver = try XCTUnwrap(game.market?.reserves?.waivers.first { $0.id == player.id })
        XCTAssertEqual(waiver.contract.current, 375)
        XCTAssertEqual(waiver.contract.guaranteed, 0)
        XCTAssertEqual(game.market?.developmentalPayEarned?[club], 142)
        game = try JSONDecoder().decode(Career.self, from: JSONEncoder().encode(game))

        let buyer = (club + 1) % game.clubs.count
        game.userClub = buyer
        game.clubs[buyer].players.removeLast()
        for id in game.clubs.indices where id != buyer {
            game.market?.dead[id] = [LeagueMarket.standardCap]
        }
        for p in game.clubs[buyer].players { game.market?.contracts[p.id] = nil }
        try game.claim(player.id)
        game.settleWaivers()
        XCTAssertTrue(game.clubs[buyer].players.contains { $0.id == player.id })
        XCTAssertEqual(game.market?.developmentalPayEarned?[club], 142)
        game.market?.payDevelopmentalWeek(10, clubs: game.clubs)
        XCTAssertEqual(game.market?.developmentalPayEarned?[buyer], 41)
        XCTAssertEqual(game.market?.contracts[player.id]?.current, 334)
    }

    func testReleaseAndReSigningCannotRefundEarnedPayOrTheFirstWeekGuarantee() throws {
        var (game, player, club) = try opening()
        game.market?.payDevelopmentalWeek(1, clubs: game.clubs)
        game.week = 2
        let original = game.market!.committed(game.clubs[club])
        try game.releasePracticePlayer(player.id)
        XCTAssertEqual(game.market?.developmentalPayEarned?[club], 12)
        XCTAssertTrue(game.market!.freeAgents.contains { $0.id == player.id })
        XCTAssertFalse(game.market!.reserves!.waivers.contains { $0.id == player.id })
        try game.signPracticePlayer(player.id)
        XCTAssertEqual(game.market?.contracts[player.id]?.current, 213)
        XCTAssertEqual(game.market!.committed(game.clubs[club]), original)
        let debt = game.market!.dead[club]?.first ?? 0
        try game.releasePracticePlayer(player.id)
        XCTAssertEqual(game.market!.dead[club]?.first, debt + 13)
        try game.signPracticePlayer(player.id)
        XCTAssertEqual(game.market!.committed(game.clubs[club]), original + 13)
    }

    func testActiveVeteranMustClearWaiversAndKeepsHisGuaranteesOnTheOldCap() throws {
        var (game, _, club) = try opening()
        let player = try XCTUnwrap(game.clubs[club].players.first { $0.age <= 25 && $0.grade < 65 })
        let contract = try Deal(annual: 5_000, years: 2, guaranteed: 6_000, shape: .even)
        game.market?.contracts[player.id] = contract
        let debt = game.market!.dead[club] ?? []
        XCTAssertThrowsError(try game.signPracticePlayer(player.id))
        try game.release(player.id)
        XCTAssertThrowsError(try game.signPracticePlayer(player.id))
        for id in game.clubs.indices where id != club { game.market?.dead[id] = [LeagueMarket.standardCap] }
        game.settleWaivers()
        let retained = game.market!.dead[club]!
        // The signing bonus speeds up, so the whole guarantee lands on this year's cap (#349).
        XCTAssertEqual(retained[0], (debt.first ?? 0) + 6_000)
        XCTAssertEqual(retained[1], (debt.count > 1 ? debt[1] : 0))
        try game.signPracticePlayer(player.id)
        XCTAssertEqual(game.market?.contracts[player.id]?.current, 225)
        XCTAssertEqual(game.market?.dead[club], retained)
    }

    func testGMCanSignAPlayerAfterClearingWaiversBeforeRivalsRecruitAtKickoff() throws {
        var (game, _, club) = try opening()
        let player = try XCTUnwrap(game.clubs[club].players.first { $0.age <= 25 && $0.grade < 65 })
        game.market?.contracts[player.id] = try Deal(annual: 750, years: 1, guaranteed: 0, shape: .even)
        game.draftArchive = [:]
        for id in game.clubs.indices where id != club { game.market?.dead[id] = [LeagueMarket.standardCap] }
        try game.release(player.id)
        XCTAssertTrue(game.openingPracticeRecruitment)
        try game.resolveMarketRound()
        XCTAssertTrue(game.market!.freeAgents.contains { $0.id == player.id })
        try game.signPracticePlayer(player.id)
        try game.advanceWeek()
        XCTAssertFalse(game.openingPracticeRecruitment)
        XCTAssertTrue(game.market!.reserves!.practice[club]!.contains { $0.id == player.id })
    }

    func testExistingPracticeContractsKeepTheirNegotiatedSalaryAndGuarantees() throws {
        var (game, player, club) = try opening()
        let deal = try Deal(annual: 750, years: 1, guaranteed: 250, shape: .even)
        game.market?.contracts[player.id] = deal
        let baseline = game.market!.committed(game.clubs[club])
        game.market?.payDevelopmentalWeek(1, clubs: game.clubs)
        XCTAssertEqual(game.practicePromotionCharge(player.id), 0)
        try game.activateReserve(player.id)
        XCTAssertEqual(game.market?.contracts[player.id], deal)
        XCTAssertEqual(game.market!.committed(game.clubs[club]), baseline)
    }
}
