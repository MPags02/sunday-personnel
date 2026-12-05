import XCTest
@testable import PersonnelCore

/// #265: a draft-day call changes both clubs' rookie classes. A rival must not trade into a class that leaves camp unable
/// to field a legal 53-man roster under the cap, even after every cut that could save money.
final class DraftPoolRoomTests: XCTestCase {
    /// A first spring with every rival squeezed so that its rookie pool, the 53-man floor and everything camp cuts could
    /// save leave only a little room.
    private func squeezedDraft() throws -> (Career, Int) {
        var career = Career(seed: 6026)
        let user = career.openings[1]
        try career.acceptJob(user)
        career.staffOffice?.secureJob = true
        for _ in 1...22 { try career.advanceWeek() }
        try career.openRetention()
        try career.openFreeAgency()
        try career.resolveMarketRound()
        var ledger = try XCTUnwrap(career.market)
        for club in career.clubs where club.id != user {
            // Nothing left to cut: each contract becomes a minimum salary and the rest is charged as dead money, so the
            // payroll is the same but no camp cut saves anything.
            var excess = 0
            for player in club.players {
                guard let deal = ledger.contracts[player.id] else { continue }
                excess += max(0, (deal.salaries.first ?? 0) - 750)
                ledger.contracts[player.id] = try Deal(annual: 750, years: 1, guaranteed: 0, shape: .even)
                ledger.extensions[player.id] = nil
            }
            ledger.dead[club.id] = [(ledger.dead[club.id]?.first ?? 0) + excess]
        }
        for club in career.clubs where club.id != user {
            // signingRoom prices one more signing in an open seat; without it the club keeps 750 less.
            let room = career.signingRoom(ledger, club: club, signing: .k) - 750 + career.campCutSavings(ledger, club: club)
            var dead = ledger.dead[club.id] ?? []
            if dead.isEmpty { dead = [0] }
            dead[0] += max(0, room - 300)
            ledger.dead[club.id] = dead
        }
        career.market = ledger
        return (career, user)
    }

    func testNoRivalTradesIntoARookieClassItCannotFitUnderTheCap() throws {
        var (career, user) = try squeezedDraft()
        try career.beginDraft()
        while career.market?.phase == .draft {
            let board = try XCTUnwrap(career.draft)
            let pick = try XCTUnwrap(board.board.filter { $0.teamID == nil }.min { ($0.publicRank ?? Int.max, $0.id) < ($1.publicRank ?? Int.max, $1.id) })
            try career.chooseProspect(pick.id)
        }
        let ledger = try XCTUnwrap(career.market)
        for club in career.clubs where club.id != user {
            let floor = ledger.committed(club) + max(0, 53 - club.players.count) * 750 - career.campCutSavings(ledger, club: club)
            XCTAssertLessThanOrEqual(floor, ledger.adjustedCap(for: club.id),
                                     "club \(club.id) ends the draft unable to fill 53 under its adjusted cap even after cuts")
        }
        // Camp can then field every rival's legal roster.
        try career.completeCampRoster(for: user)
        XCTAssertNoThrow(try career.startNextSeason())
    }

    func testTheRoomCheckCountsTheRookiesAndTheSeatsBothSidesWouldHold() throws {
        var (career, user) = try squeezedDraft()
        try career.beginDraft()
        let board = try XCTUnwrap(career.draft)
        let ledger = try XCTUnwrap(career.market)
        let seller = try XCTUnwrap(board.onClock).owner
        let buyer = try XCTUnwrap(career.clubs.indices.first { $0 != user && $0 != seller && !career.remainingDraftSelections(of: $0).isEmpty })
        let held = career.remainingDraftSelections(of: buyer)
        let club = career.clubs[buyer]
        let room = career.draftPoolRoom(ledger, club: club, holding: held)
        // Isolate an additional carry with the same payroll, rookie prices and roster floor.
        var carried = ledger
        let addedRoom = 1_000
        let rollover = (ledger.capRollover?.amount(for: buyer) ?? 0) + addedRoom
        let existingDead = ledger.dead[buyer]?.first ?? 0
        carried.dead[buyer] = [existingDead + ledger.capRoom(for: club) - rollover]
        carried.closeCapYear(board.year, clubs: [club])
        carried.dead = ledger.dead
        XCTAssertEqual(carried.capRollover?.amount(for: buyer), rollover)
        XCTAssertEqual(career.draftPoolRoom(carried, club: club, holding: held), room + addedRoom)
        let moved = career.draftPoolRoom(ledger, club: career.clubs[buyer], holding: Array(held.dropFirst()) + [board.cursor])
        XCTAssertEqual(room - moved, board.quote(at: board.cursor).annual - board.quote(at: held[0]).annual,
                       "moving up costs the difference between the two slots")
        let fewer = career.draftPoolRoom(ledger, club: career.clubs[buyer], holding: Array(held.dropFirst()))
        // Giving a pick away frees its slot; the seat it leaves costs a minimum salary unless position needs already set the floor.
        XCTAssertTrue([board.quote(at: held[0]).annual - 750, board.quote(at: held[0]).annual].contains(fewer - room), "\(fewer - room)")
        // A rival with no room does not take a call that would cost it more, and the GM's own club is never blocked.
        let back = board.order[held[0]]
        let extra = try XCTUnwrap(career.availablePicks(buyer).first { $0.id != back.id && $0.year == board.year + 1 })
        let bid = DraftClockBid(slot: board.cursor + 1, buyer: buyer, seller: seller, offered: [back.id, extra.id],
                                currentRight: board.onClock!.id, target: board.board.first { $0.teamID == nil }!.id)
        let fits = career.draftTradeFits(bid, draft: board, user: user)
        let save = career.campCutSavings(ledger, club: career.clubs[buyer])
        XCTAssertEqual(fits, moved + save >= min(0, room + save) && career.sellerFits(bid, board: board, ledger: ledger, user: user))
    }
}

extension DraftPoolRoomTests {
    func testASellerWithNoRoomDoesNotTakeTwoPicksItCannotSign() throws {
        var (career, user) = try squeezedDraft()
        try career.beginDraft()
        // Control returns with the GM on the clock; hand that pick to a rival seller for this check.
        let seller = (user + 1) % career.clubs.count
        var office = try XCTUnwrap(career.draft)
        office.order[office.cursor].owner = seller
        career.draft = office
        let board = try XCTUnwrap(career.draft)
        var ledger = try XCTUnwrap(career.market)
        let current = try XCTUnwrap(board.onClock)
        let sellerBefore = career.remainingDraftSelections(of: seller)
        // A buyer offering two of this draft's picks, which together cost the seller more than the pick it gives up.
        var found: (bid: DraftClockBid, cost: Int)?
        search: for buyer in career.clubs.indices where buyer != user && buyer != seller {
            let held = career.remainingDraftSelections(of: buyer)
            for pair in held.indices.dropFirst() {
                let given = [held[0], held[pair]]
                let after = sellerBefore.filter { $0 != board.cursor } + given
                let cost = career.draftPoolRoom(ledger, club: career.clubs[seller], holding: sellerBefore)
                    - career.draftPoolRoom(ledger, club: career.clubs[seller], holding: after)
                guard cost > 0 else { continue }
                found = (DraftClockBid(slot: board.cursor + 1, buyer: buyer, seller: seller,
                                       offered: given.map { board.order[$0].id }, currentRight: current.id,
                                       target: board.board.first { $0.teamID == nil }!.id), cost)
                ledger.dead[buyer] = [0]
                break search
            }
        }
        let (bid, cost) = try XCTUnwrap(found)
        // The seller can afford its own pick but not the two it would get, even after every saving cut.
        let spare = career.draftPoolRoom(ledger, club: career.clubs[seller], holding: sellerBefore)
            + career.campCutSavings(ledger, club: career.clubs[seller])
        var dead = ledger.dead[seller] ?? [0]
        if dead.isEmpty { dead = [0] }
        dead[0] += spare - cost / 2
        ledger.dead[seller] = dead
        career.market = ledger
        XCTAssertGreaterThanOrEqual(career.draftPoolRoom(ledger, club: career.clubs[seller], holding: sellerBefore)
            + career.campCutSavings(ledger, club: career.clubs[seller]), 0)
        XCTAssertFalse(career.draftTradeFits(bid, draft: board, user: user))
        XCTAssertTrue(career.draftTradeFits(bid, draft: board, user: seller), "the GM's own club is never blocked")
    }
}

extension DraftPoolRoomTests {
    func testCampCutSavingsCountOnlyWhatAReleaseWouldFree() throws {
        var career = Career(seed: 6026)
        try career.acceptJob(career.openings[1])
        let club = career.clubs[(career.openings.first ?? 0 + 1) % career.clubs.count]
        var ledger = try XCTUnwrap(career.market)
        for player in club.players { ledger.contracts[player.id] = try Deal(annual: 750, years: 1, guaranteed: 0, shape: .even) }
        XCTAssertEqual(career.campCutSavings(ledger, club: club), 0, "a minimum salary saves nothing")
        let open = try Deal(annual: 5_000, years: 2, guaranteed: 0, shape: .even)
        let guaranteed = try Deal(annual: 5_000, years: 2, guaranteed: 10_000, shape: .even)
        ledger.contracts[club.players[0].id] = open
        XCTAssertEqual(career.campCutSavings(ledger, club: club), 5_000 - (open.releaseCharges.first ?? 0) - 750)
        ledger.contracts[club.players[0].id] = guaranteed
        XCTAssertEqual(career.campCutSavings(ledger, club: club), max(0, 5_000 - (guaranteed.releaseCharges.first ?? 0) - 750),
                       "guaranteed money stays on the cap")
        XCTAssertLessThan(career.campCutSavings(ledger, club: club), 5_000 - 750)
    }
}

private extension Career {
    func sellerFits(_ bid: DraftClockBid, board: DraftOffice, ledger: LeagueMarket, user: Int) -> Bool {
        guard bid.seller != user else { return true }
        let before = remainingDraftSelections(of: bid.seller)
        let given = bid.offered.compactMap { id in board.order.indices.dropFirst(board.cursor).first { board.order[$0].id == id } }
        let after = before.filter { $0 != board.cursor } + given
        let save = campCutSavings(ledger, club: clubs[bid.seller])
        return draftPoolRoom(ledger, club: clubs[bid.seller], holding: after) + save >= min(0, draftPoolRoom(ledger, club: clubs[bid.seller], holding: before) + save)
    }
}
