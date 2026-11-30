import Foundation
import XCTest
@testable import PersonnelCore

final class PostseasonDraftPoolTests: XCTestCase {
    func testSettledSlotsFundTheUpcomingClassBeforeTheDraftOpens() throws {
        var game = Career(seed: 36_532)
        try game.acceptJob(game.openings[0])
        XCTAssertNil(game.draft?.finalFirstRoundSlots)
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
        XCTAssertEqual(reopened.signingRoom(ledger, club: reopened.clubs[late], signing: .rb),
                       game.signingRoom(ledger, club: game.clubs[late], signing: .rb))

        try game.openFreeAgency()
        game.market?.round = 2
        let preDraft = try XCTUnwrap(game.market)
        let before = game.clubs[late]
        let room = game.signingRoom(preDraft, club: before, signing: .rb)
        try game.beginDraft()
        let opened = try XCTUnwrap(game.draft)
        for (index, right) in opened.order.enumerated() {
            XCTAssertEqual(index + 1, (right.round - 1) * 32 + slots[right.original])
        }
        // The draft may automatically take opposing picks before the GM is on the clock.
        var notYetPicked = game
        notYetPicked.draft?.cursor = 0
        XCTAssertEqual(notYetPicked.signingRoom(preDraft, club: before, signing: .rb), room)
    }
}
