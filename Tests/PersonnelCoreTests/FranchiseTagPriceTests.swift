import XCTest
@testable import PersonnelCore

final class FranchiseTagPriceTests: XCTestCase {
    /// The same pool the tender price uses: active, injured and practice players under contract.
    private func annuals(at position: Position, in game: Career, excluding: Set<Int> = []) -> [Int] {
        let ledger = game.market!
        var signed = game.clubs.flatMap(\.players)
        if let reserves = ledger.reserves {
            signed += reserves.injured.values.flatMap { $0 } + reserves.practice.values.flatMap { $0 }
        }
        return signed.filter { $0.position == position && !excluding.contains($0.id) }
            .compactMap { ledger.contracts[$0.id]?.regularMarketAnnual }.sorted(by: >)
    }

    private func topFiveMean(_ values: [Int]) -> Int {
        let top = values.prefix(5)
        return top.reduce(0, +) / max(1, top.count)
    }

    func testAnEarlierTenderNeverSetsTheNextTagButAnOrdinaryTopContractStillDoes() throws {
        var game = Career(seed: 58_011)
        let user = game.openings[0]
        try game.acceptJob(user)
        while !game.seasonEnded { try game.advanceWeek() }
        // Settled waivers could move players before the price is frozen. Keep the pool fixed for this check.
        game.market?.reserves?.waivers = []
        let rivals = game.clubs.map(\.id).filter { $0 != user }
        let passer = try XCTUnwrap(game.clubs[rivals[0]].depth(at: .qb).first)
        let receiver = try XCTUnwrap(game.clubs[rivals[1]].depth(at: .wr).first)
        // Each tender is far above every ordinary deal at its position, so it would lead any top five.
        for (player, position) in [(passer, Position.qb), (receiver, .wr)] {
            let price = (annuals(at: position, in: game).first ?? 750) * 2
            game.market?.contracts[player.id] = try Deal(annual: price, years: 1, guaranteed: price, shape: .even)
        }
        let tenders: Set<Int> = [passer.id, receiver.id]
        let ordinary = [Position.qb, .wr].map { topFiveMean(annuals(at: $0, in: game, excluding: tenders)) }
        let unmarked = [Position.qb, .wr].map { topFiveMean(annuals(at: $0, in: game)) }
        XCTAssertNotEqual(ordinary, unmarked)

        var tagged = game
        tagged.market?.taggedPlayers = [rivals[0]: passer.id, rivals[1]: receiver.id]
        try tagged.openRetention()
        XCTAssertEqual(tagged.market?.frozenTagPrices?["QB"], ordinary[0])
        XCTAssertEqual(tagged.market?.frozenTagPrices?["WR"], ordinary[1])
        XCTAssertEqual(tagged.market?.taggedPlayers, [:])

        // A save without tag marks treats every contract as an ordinary deal, so the same top contract sets the price.
        var older = game
        older.market?.taggedPlayers = nil
        try older.openRetention()
        XCTAssertEqual(older.market?.frozenTagPrices?["QB"], unmarked[0])
        XCTAssertEqual(older.market?.frozenTagPrices?["WR"], unmarked[1])
    }
}
