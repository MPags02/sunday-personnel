import XCTest
@testable import PersonnelCore

/// A rival front office shortlists trade targets, and the free agent it could sign instead, by its staff's read,
/// never by a read with no film behind it.
final class RivalTradeTargetReadTests: XCTestCase {
    func testTargetsAndTheFreeAgentAlternativeUseTheBuyersStaffRead() throws {
        var game = Career(seed: 684)
        let user = game.openings[0]
        try game.acceptJob(user)
        let market = try XCTUnwrap(game.market)
        var checked = 0, blindDiffers = 0
        for buyer in game.clubs.filter({ $0.id != user }).prefix(6) {
            for position in [Position.wr, .cb, .lb, .og] {
                let need = RivalTradeNeed(club: buyer.id, position: position, purpose: .upgrade, priority: 1,
                                          minimumGrade: 58, reason: "")
                let room = game.signingRoom(market, club: buyer, signing: position)
                let free = market.freeAgents.filter {
                    $0.position == position && $0.weeksOut == 0 && game.evaluation(of: $0, for: buyer.id).estimate <= max(0, room)
                }
                func shortlist(_ read: (Athlete) -> Int) -> [Int: Int] {
                    let minimum = max(need.minimumGrade, (free.map(read).max() ?? 40) + 3)
                    var scores: [Int: Int] = [:]
                    for seller in game.clubs where seller.id != buyer.id {
                        let healthy = seller.depth(at: position).filter { $0.weeksOut == 0 }
                        let jobs = position.startingJobs(in: seller.plan)
                        guard healthy.count > jobs else { continue }
                        let successor = healthy.dropFirst(jobs).map { game.staffGrade(of: $0, for: buyer.id) }.max() ?? 0
                        for (rank, player) in healthy.enumerated() {
                            guard let deal = market.contracts[player.id], deal.years > 0 else { continue }
                            let expiring = deal.years == 1 && market.extensions[player.id] == nil
                            guard rank >= jobs || (expiring && successor >= game.staffGrade(of: player, for: buyer.id) - 3) else { continue }
                            guard read(player) >= minimum else { continue }
                            scores[player.id] = read(player) - min(15, 5 * deal.current / max(750, position.starterSalary))
                        }
                    }
                    return scores
                }
                let found = game.rivalTradeTargets(for: need, excluding: [])
                let staff = shortlist { game.staffGrade(of: $0, for: buyer.id) }
                XCTAssertEqual(Dictionary(uniqueKeysWithValues: found.map { ($0.player.id, $0.score) }), staff, "\(buyer.id) \(position)")
                if shortlist({ Evaluation.grade($0, observer: buyer.id) }) != staff { blindDiffers += 1 }
                checked += 1
            }
        }
        XCTAssertEqual(checked, 24)
        XCTAssertGreaterThan(blindDiffers, checked / 2, "A read without film would shortlist different players or scores.")
    }
}
