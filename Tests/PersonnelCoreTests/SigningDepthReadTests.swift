import XCTest
@testable import PersonnelCore

/// The suggested depth slot for the GM's new signing uses his staff's read of the signing and of the players ahead
/// of him. The suggestion never reorders the GM's depth chart, and accepting it moves only the new signing.
final class SigningDepthReadTests: XCTestCase {
    func testSuggestedSlotUsesTheStaffReadAndLeavesTheGMsOrder() throws {
        var checked = 0, blindDiffers = 0
        for seed in [UInt64(803), 684] {
            for level in stride(from: 56.0, through: 84.0, by: 2.0) {
                var game = Career(seed: seed)
                // Openings shift with every engine change. Keep the club this example was built around.
                let club = seed == 803 ? 30 : 6
                game.openings = [club]
                try game.acceptJob(club)
                let target = game.market?.phase == .season ? game.year - 1 : game.year
                game.market?.lastRosterSeason = FiledRosterSeason(year: target, complete: false,
                                                                  playersByClub: [club: Set(game.clubs[club].players.map(\.id))])
                for i in game.clubs[club].players.indices { game.clubs[club].players[i].weeksOut = 0 }
                // The GM's own order: reverse whatever the roster had, so it follows no single read.
                let receivers = game.clubs[club].depth(at: .wr)
                game.clubs[club].players.removeAll { $0.position == .wr }
                game.clubs[club].players += receivers.reversed()
                var arrival = try XCTUnwrap(game.market?.freeAgents.first { $0.position == .wr })
                arrival.skills = Skills(power: level, speed: level, technique: level, awareness: level, hands: level, stamina: level)
                arrival.weeksOut = 0
                game.market?.freeAgents.removeAll { $0.id == arrival.id }
                game.clubs[club].players.append(arrival)
                let terms = try Deal(annual: 1_000, years: 1, guaranteed: 1_000, shape: .even)
                let entry = SpringMarketEntry(player: arrival, signing: SigningReport(year: game.year + 1, week: 1, club: club,
                    bidders: 1, terms: terms, reason: ""), bid: SpringBid(terms: terms, outcome: .signed, counter: nil, interestedClub: nil))
                game.market?.phase = .freeAgency
                game.market?.lastBiddingRound = SpringBiddingRound(year: game.year + 1, number: 1, managedClub: club, entries: [entry])
                let order = game.clubs[club].depth(at: .wr).map(\.id)
                let ahead = Array(game.clubs[club].depth(at: .wr).dropLast())
                func slot(_ read: (Athlete) -> Int) -> Int? {
                    let grade = read(arrival)
                    return ahead.firstIndex { read($0) < grade }
                }
                let staff = slot { game.staffGrade(of: $0, for: club) }
                let depth = try XCTUnwrap(game.signingDepth(for: arrival.id))
                XCTAssertEqual(depth.placement?.rank, staff, "seed \(seed) level \(level)")
                XCTAssertEqual(game.clubs[club].depth(at: .wr).map(\.id), order, "A suggestion never moves anyone.")
                if slot({ Evaluation.grade($0, observer: club) }) != staff { blindDiffers += 1 }
                checked += 1
                if let placement = depth.placement {
                    try game.placeSigning(arrival.id, placementKey: placement.key)
                    let placed = game.clubs[club].depth(at: .wr).map(\.id)
                    XCTAssertEqual(placed.firstIndex(of: arrival.id), placement.rank)
                    XCTAssertEqual(placed.filter { $0 != arrival.id }, order.filter { $0 != arrival.id },
                                   "Accepting the suggestion keeps the GM's order of everyone else.")
                }
            }
        }
        XCTAssertEqual(checked, 30)
        XCTAssertGreaterThan(blindDiffers, 0, "A read without film would suggest a different slot for some signings.")
    }
}
