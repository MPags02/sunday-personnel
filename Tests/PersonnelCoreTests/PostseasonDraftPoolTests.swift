import Foundation
import XCTest
@testable import PersonnelCore

final class PostseasonDraftPoolTests: XCTestCase {
    func testSettledSlotsFundTheUpcomingClassBeforeTheDraftOpens() throws {
        var game = Career(seed: 36_532)
        try game.acceptJob(game.openings[0])
        XCTAssertNil(game.draft?.finalFirstRoundSlots)
        let forecast = try XCTUnwrap(game.pickRights?.first { $0.year == game.year + 1 })
        XCTAssertNil(game.knownDraftSlot(forecast))
        XCTAssertFalse(game.pickLabel(forecast).contains("#"))
        while !game.seasonEnded { try game.advanceWeek() }
        let ranks = game.upcomingDraftPriority
        let late = try XCTUnwrap(ranks.last)
        let early = try XCTUnwrap(ranks.first)
        let slots = try XCTUnwrap(game.draft?.finalFirstRoundSlots)
        XCTAssertEqual(slots[late], 32)
        XCTAssertEqual(slots[early], 1)
        XCTAssertNil(game.draft?.onClock)
        try game.openRetention()
        let classYear = game.year + 1
        let traded = try XCTUnwrap(game.pickRights?.firstIndex { $0.year == classYear && $0.original == early && $0.round == 1 })
        game.pickRights?[traded].owner = late
        let ledger = try XCTUnwrap(game.market)
        var withoutPositions = game
        withoutPositions.draft?.finalFirstRoundSlots = nil
        let owned = try XCTUnwrap(game.pickRights).filter { $0.owner == late && $0.year == classYear }
        let acquired = try XCTUnwrap(owned.first { $0.original == early && $0.round == 1 })
        XCTAssertEqual(game.knownDraftSlot(acquired)?.slot, 1)
        XCTAssertTrue(game.tradeOfferPickLabel(acquired).contains(game.clubs[early].name))
        let futureRight = try XCTUnwrap(game.pickRights?.first { $0.year == classYear + 1 })
        XCTAssertNil(game.knownDraftSlot(futureRight))
        let rookieQuotes = try owned.map { try XCTUnwrap(game.knownDraftSlot($0)) }
        let tradePrices = owned.map { game.expectedPickValue($0) }
        let expected = owned.reduce(0) { amount, pick in
            let start = (pick.round - 1) * 32
            return amount + RookieScale.annual(slot: start + 1) - RookieScale.annual(slot: start + slots[pick.original])
        }
        XCTAssertGreaterThan(expected, 0)
        for offset in [0, 1, 3] {
            let corrected = game.signingRoom(ledger, club: game.clubs[late], signing: .rb, offset: offset)
            let original = withoutPositions.signingRoom(ledger, club: game.clubs[late], signing: .rb, offset: offset)
            XCTAssertEqual(corrected - original, expected)
        }
        let future = game.signingRoom(ledger, club: game.clubs[late], signing: .rb, offset: 4)
        XCTAssertEqual(future, withoutPositions.signingRoom(ledger, club: game.clubs[late], signing: .rb, offset: 4))

        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let saves = CareerDisk(directory: folder)
        try saves.save(withoutPositions)
        let reopened = try saves.load(game.id)
        XCTAssertEqual(reopened.draft?.finalFirstRoundSlots, slots)
        XCTAssertNil(reopened.draft?.onClock)
        XCTAssertEqual(reopened.knownDraftSlot(acquired), game.knownDraftSlot(acquired))
        XCTAssertEqual(reopened.signingRoom(ledger, club: reopened.clubs[late], signing: .rb),
                       game.signingRoom(ledger, club: game.clubs[late], signing: .rb))

        try game.openFreeAgency()
        game.market?.round = 2
        let preDraft = try XCTUnwrap(game.market)
        let before = game.clubs[late]
        let room = game.signingRoom(preDraft, club: before, signing: .rb)
        let preDraftOwners = Dictionary(uniqueKeysWithValues: (game.pickRights ?? []).map { ($0.id, $0.owner) })
        try game.beginDraft()
        let opened = try XCTUnwrap(game.draft)
        for (index, right) in opened.order.enumerated() {
            XCTAssertEqual(index + 1, (right.round - 1) * 32 + slots[right.original])
        }
        XCTAssertEqual(try owned.map { try XCTUnwrap(game.knownDraftSlot($0)) }, rookieQuotes)
        XCTAssertEqual(owned.map { game.expectedPickValue($0) }, tradePrices)
        XCTAssertNil(game.knownDraftSlot(futureRight))
        // The draft may automatically take opposing picks, and clubs may trade for the pick on the clock,
        // before the GM is on the clock. Before any of that, opening the clock alone leaves the room unchanged.
        var notYetPicked = game
        notYetPicked.draft?.cursor = 0
        for index in notYetPicked.pickRights?.indices ?? 0..<0 {
            if let owner = preDraftOwners[notYetPicked.pickRights![index].id] { notYetPicked.pickRights![index].owner = owner }
        }
        for index in notYetPicked.draft?.order.indices ?? 0..<0 {
            if let owner = preDraftOwners[notYetPicked.draft!.order[index].id] { notYetPicked.draft!.order[index].owner = owner }
        }
        XCTAssertEqual(notYetPicked.signingRoom(preDraft, club: before, signing: .rb), room)
    }

    func testSettledPickSwapAndFuturePickRiskBeforeAndAfterOpeningTheClock() throws {
        // The example needs second-round picks that neither club traded away in the league it inherits.
        var found: Career?
        for seed in UInt64(96_317)...96_347 where found == nil {
            var candidate = Career(seed: seed)
            try candidate.acceptJob(candidate.openings[0])
            let user = try XCTUnwrap(candidate.userClub), other = (user + 1) % 32, next = candidate.year + 1
            if candidate.availablePicks(user).contains(where: { $0.year == next && $0.round == 2 }),
               candidate.availablePicks(other).contains(where: { $0.year == next && $0.round == 2 }),
               candidate.availablePicks(other).contains(where: { $0.year == next + 1 && $0.round == 2 }) { found = candidate }
        }
        var game = try XCTUnwrap(found)
        let buyer = try XCTUnwrap(game.userClub)
        let seller = (buyer + 1) % 32
        let year = game.year + 1
        let offered = try XCTUnwrap(game.availablePicks(buyer).first { $0.year == year && $0.round == 2 })
        let wanted = try XCTUnwrap(game.availablePicks(seller).first { $0.year == year && $0.round == 2 })
        let future = try XCTUnwrap(game.availablePicks(seller).first { $0.year == year + 1 && $0.round == 2 })
        func swap(_ right: PickRight) -> TradeProposal {
            TradeProposal(id: 1, buyer: buyer, seller: seller, offered: TradeAssets(picks: [offered.id]),
                          wanted: TradeAssets(picks: [right.id]), year: year - 1, week: 1)
        }
        game.draft?.finalFirstRoundSlots = Array(1...32)
        game.market?.phase = .freeAgency
        let reserve = try XCTUnwrap(game.tradeImpact(swap(wanted), for: buyer).first { $0.contains("unsigned rookie salaries") })
        var forecast = game
        forecast.draft?.finalFirstRoundSlots = nil
        XCTAssertFalse(forecast.tradeImpact(swap(wanted), for: buyer).contains { $0.contains("unsigned rookie salaries") })
        func checkPrices(_ game: Career) throws {
            let incoming = game.expectedPickValue(offered)
            let settled = try game.assess(swap(wanted))
            XCTAssertTrue(settled.feasible)
            XCTAssertEqual(settled.difference, Int(game.expectedPickValue(wanted) - incoming))
            let mixed = try game.assess(swap(future))
            XCTAssertTrue(mixed.feasible)
            XCTAssertEqual(mixed.difference, Int(game.expectedPickValue(future) * 1.05 - incoming))
        }
        try checkPrices(game)
        let before = try game.assess(swap(wanted))
        let rights = try XCTUnwrap(game.pickRights)
        game.draft?.order = rights.filter { $0.year == year }.sorted {
            ($0.round, $0.original) < ($1.round, $1.original)
        }
        game.market?.phase = .draft
        try checkPrices(game)
        XCTAssertTrue(game.tradeImpact(swap(wanted), for: buyer).contains(reserve))
        XCTAssertEqual(try game.assess(swap(wanted)), before)
        var legacy = game
        legacy.draft?.usesSlotPricing = nil
        let index = try XCTUnwrap(legacy.draft?.order.firstIndex { $0.id == wanted.id })
        XCTAssertEqual(legacy.knownDraftSlot(wanted), legacy.draft?.quote(at: index))
        game.draft?.cursor = 64
        XCTAssertThrowsError(try game.assess(swap(wanted))) { XCTAssertEqual($0 as? TradeError, .ownership) }
    }
}
