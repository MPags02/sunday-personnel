import XCTest
@testable import PersonnelCore

final class PracticePoachingTests: XCTestCase {
    private func opened() throws -> (game: Career, user: Int) {
        var game = Career(seed: 783)
        let user = game.openings[1]
        try game.acceptJob(user)
        // Rivals recruit practice players at kickoff once a draft class is on file.
        game.draftArchive = [:]
        try game.advanceWeek()
        return (game, user)
    }

    /// Rivals fill their own squads toward the limit; the GM's squad is his to fill.
    func testRivalsFillTheirOwnSquadsAndTheGMsIsLeftToHim() throws {
        var fresh = Career(seed: 783)
        let user = fresh.openings[1]
        try fresh.acceptJob(user)
        fresh.draftArchive = [:]
        let before = fresh.market?.reserves?.practice[user]?.map(\.id) ?? []
        try fresh.advanceWeek()
        let lists = try XCTUnwrap(fresh.market?.reserves)
        XCTAssertEqual(lists.practice[user]?.map(\.id) ?? [], before, "the GM's practice squad was changed for him")
        let rivals = fresh.clubs.indices.filter { $0 != user }.map { lists.practice[$0]?.count ?? 0 }
        let signed = rivals.reduce(0, +)
        XCTAssertGreaterThan(signed, 0, "no rival recruited a practice player")
        XCTAssertTrue(rivals.allSatisfy { $0 <= Career.practiceSquadLimit })
        // The clubs take turns, so a small pool is shared and not emptied by the first club in line.
        XCTAssertGreaterThanOrEqual(rivals.filter { $0 > 0 }.count, min(signed, 8), "\(rivals)")
        for club in fresh.clubs.indices where club != user {
            let rooms = Dictionary(grouping: lists.practice[club] ?? [], by: \.position)
            for (position, players) in rooms {
                XCTAssertLessThanOrEqual(players.count, max(1, position.rosterSize / 2), "\(position) is overloaded")
            }
        }
    }

    /// The GM can sign an unprotected practice player from another club to his 53, and never a protected one.
    func testTheGMSignsAnUnprotectedPlayerOffARivalsSquad() throws {
        var (game, user) = try opened()
        // Give one rival a squad deeper than its protection, whatever the market held at kickoff.
        let holder = try XCTUnwrap(game.clubs.indices.first { $0 != user })
        var ledger = try XCTUnwrap(game.market)
        var lists = ledger.reserves ?? ReserveLists()
        while (lists.practice[holder]?.count ?? 0) < Career.practiceProtectionLimit + 2, !ledger.freeAgents.isEmpty {
            let player = ledger.freeAgents.removeFirst()
            ledger.contracts[player.id] = Deal(developmental: .practice, week: 1)
            lists.practice[holder, default: []].append(player)
        }
        ledger.reserves = lists
        game.market = ledger
        let targets = game.practiceTargets(for: user)
        let target = try XCTUnwrap(targets.first { $0.owner == holder })
        XCTAssertEqual(targets.filter { $0.owner == holder }.count, (lists.practice[holder]?.count ?? 0) - Career.practiceProtectionLimit)
        XCTAssertFalse(targets.contains { $0.owner == user })
        let shielded = game.practiceProtection(for: target.owner)
        XCTAssertLessThanOrEqual(shielded.count, Career.practiceProtectionLimit)
        XCTAssertFalse(targets.contains { shielded.contains($0.id) })
        if let guarded = shielded.first {
            XCTAssertThrowsError(try game.signFromPracticeSquad(guarded))
        }
        // Open a roster spot the plain way if the club is full.
        if game.clubs[user].players.count >= 53, let last = game.clubs[user].players.last {
            XCTAssertThrowsError(try game.signFromPracticeSquad(target.id))
            try game.release(last.id, from: user)
        }
        let room = try XCTUnwrap(game.market?.capRoom(for: game.clubs[user]))
        let charge = game.practiceSigningToActiveCharge(target.id)
        try XCTSkipIf(charge > room, "this club cannot afford any signing")
        let count = game.clubs[user].players.count
        try game.signFromPracticeSquad(target.id)
        XCTAssertEqual(game.clubs[user].players.count, count + 1)
        XCTAssertEqual(game.clubs[user].players.last?.id, target.id, "the newcomer goes to the bottom of the GM's chart")
        XCTAssertFalse(game.market?.reserves?.practice[target.owner]?.contains { $0.id == target.id } ?? false)
        XCTAssertEqual(game.market?.contracts[target.id]?.developmentalPay, .active)
        XCTAssertEqual(try XCTUnwrap(game.market?.capRoom(for: game.clubs[user])), room - charge)
    }

    /// The GM's protection holds up to the limit, and a rival in need takes only an unprotected player.
    func testTheGMsProtectionIsHonoredAndLimited() throws {
        var (game, user) = try opened()
        var lists = try XCTUnwrap(game.market?.reserves)
        // Give the GM a squad from the rivals' own, so the test does not depend on what the market held.
        var borrowed: [Athlete] = []
        for club in game.clubs.indices where club != user {
            while borrowed.count < 6, let player = lists.practice[club]?.popLast() { borrowed.append(player) }
        }
        try XCTSkipIf(borrowed.count < 6, "the league holds too few practice players")
        lists.practice[user] = borrowed
        game.market?.reserves = lists
        for player in borrowed.prefix(Career.practiceProtectionLimit) { try game.setPracticeProtection(player.id, protected: true) }
        XCTAssertThrowsError(try game.setPracticeProtection(borrowed[4].id, protected: true), "a fifth protection was allowed")
        XCTAssertEqual(game.practiceProtection(for: user), Set(borrowed.prefix(4).map(\.id)))
        let rival = try XCTUnwrap(game.clubs.indices.first { $0 != user && game.clubs[$0].players.count < 53 }
                                  ?? game.clubs.indices.first { $0 != user })
        if game.clubs[rival].players.count >= 53, let last = game.clubs[rival].players.last { try game.release(last.id, from: rival) }
        XCTAssertThrowsError(try game.signFromPracticeSquad(borrowed[0].id, for: rival))
        let room = try XCTUnwrap(game.market?.capRoom(for: game.clubs[rival]))
        try XCTSkipIf(game.practiceSigningToActiveCharge(borrowed[5].id) > room, "the rival cannot afford any signing")
        try game.signFromPracticeSquad(borrowed[5].id, for: rival)
        XCTAssertTrue(game.clubs[rival].players.contains { $0.id == borrowed[5].id })
        XCTAssertFalse(game.market?.reserves?.practice[user]?.contains { $0.id == borrowed[5].id } ?? false)
        // The Office hears of it the week after.
        game.week += 1
        XCTAssertEqual(game.practiceDepartures(from: user).count, 1)
        try game.setPracticeProtection(borrowed[0].id, protected: false)
        XCTAssertEqual(game.practiceProtection(for: user).count, 3)
    }

    /// A career saved before practice protection existed still loads.
    func testOlderReserveListsLoadWithoutProtection() throws {
        let lists = ReserveLists()
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(lists)) as? [String: Any])
        object.removeValue(forKey: "practiceProtected")
        let loaded = try JSONDecoder().decode(ReserveLists.self, from: JSONSerialization.data(withJSONObject: object))
        XCTAssertNil(loaded.practiceProtected)
    }
}
