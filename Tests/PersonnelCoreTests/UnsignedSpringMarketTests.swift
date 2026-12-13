import XCTest
@testable import PersonnelCore

final class UnsignedSpringMarketTests: XCTestCase {
    func testUninterruptedVeteranKeepsHisTermsButNewEntrantsSetTheirOwnPrice() throws {
        var game = Career(seed: 6184)
        let club = game.openings[0]
        try game.acceptJob(club)
        // The priciest free agent, so his ask still has room to fall to backup pay in camp.
        let veteran = try XCTUnwrap(game.market?.freeAgents.max { a, b in
            let left = game.evaluation(of: a, for: club).estimate, right = game.evaluation(of: b, for: club).estimate
            return left == right ? a.id > b.id : left < right
        })
        let other = try XCTUnwrap(game.market?.freeAgents.first { $0.position == .lb })
        game.market?.phase = .freeAgency
        game.market?.round = 7
        game.market?.freeAgents = [veteran]
        try game.beginDraft()
        XCTAssertEqual(game.market?.unsignedSpringMarket?.players, [veteran.id])
        let upcoming = game.year + 1
        game.market?.phase = .camp
        game.campGamesPlayed = MedicalCalendar.exhibitions
        let late = game.evaluation(of: veteran, for: club)
        let campTarget = game.market!.acceptanceTarget(for: late)
        XCTAssertEqual(campTarget, Double(LeagueMarket.backupPay), accuracy: 0.001, "camp ends with his ask at backup pay (#410)")
        game.year = upcoming
        game.week = 1
        game.market?.phase = .season
        game.market?.round = 0
        game.market?.freeAgents.append(other)
        let opening = game.evaluation(of: veteran, for: club)
        XCTAssertNotNil(opening.unsignedMarketNote)
        XCTAssertEqual(game.market!.acceptanceTarget(for: opening), campTarget, accuracy: 0.001, "the season opens where camp left it")
        let fresh = game.evaluation(of: other, for: club)
        XCTAssertNil(fresh.unsignedMarketNote)
        XCTAssertEqual(game.market!.acceptanceTarget(for: fresh), 0.91 * Double(fresh.estimate), accuracy: 0.001)
        let exit = try XCTUnwrap(game.releaseOptions(for: veteran, club: club).first)
        let high = try Deal(annual: 12_000, years: 1, guaranteed: 12_000, shape: .even)
        try game.makeOffer(to: veteran.id, deal: high, releasing: exit.id)
        try game.resolveMarketRound()
        XCTAssertEqual(game.market?.signings?[veteran.id]?.club, club)
        XCTAssertFalse(game.market!.unsignedSpringMarket!.players.contains(veteran.id))
        try game.release(veteran.id)
        XCTAssertNil(game.evaluation(of: veteran, for: club).unsignedMarketNote)
        game.market?.unsignedSpringMarket?.players.insert(other.id)
        var young = other
        young.age = 24
        young.skills = Skills(power: 40, speed: 40, technique: 40, awareness: 40, hands: 40, stamina: 40)
        game.market?.freeAgents = [young]
        try game.signPracticePlayer(young.id, for: club, waiting: [])
        try game.releasePracticePlayer(young.id)
        XCTAssertNil(game.evaluation(of: young, for: club).unsignedMarketNote)
    }

    func testOlderSaveCarriesOnlyAnObservedUninterruptedBidFromTheCorrectSpring() throws {
        var game = Career(seed: 5531)
        let club = game.openings[0]
        try game.acceptJob(club)
        let agents = Array(game.market!.freeAgents.prefix(3))
        let low = try Deal(annual: 750, years: 1, guaranteed: 0, shape: .even)
        let declined = SpringBid(terms: low, outcome: .declined, counter: nil, interestedClub: nil)
        let entries = agents.prefix(2).map { SpringMarketEntry(player: $0, signing: nil, bid: declined) }
        game.market?.lastBiddingRound = SpringBiddingRound(year: game.year, number: 5, managedClub: club, entries: entries)
        game.market?.transactionSeasons = [game.year: [LeagueTransaction(phase: .camp, week: 0, summary: "Released",
                                                      clubIDs: [club], playerIDs: [agents[1].id])]]
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let disk = CareerDisk(directory: folder)
        try disk.save(game)
        var restored = try disk.load(game.id)
        XCTAssertEqual(restored.market?.unsignedSpringMarket?.players, [agents[0].id])
        XCTAssertEqual(restored.evaluation(of: agents[0], for: club).unsignedSpringRound, 6)
        XCTAssertNil(restored.evaluation(of: agents[1], for: club).unsignedSpringRound)
        XCTAssertNil(restored.evaluation(of: agents[2], for: club).unsignedSpringRound)
        restored.year += 1
        XCTAssertNil(restored.evaluation(of: agents[0], for: club).unsignedSpringRound)
        try disk.save(restored)
        XCTAssertEqual(try disk.load(restored.id), restored)
    }
}
