// Read-only snapshots of each club's real spring search, followed by normal round settlement.
// Compile as in ObserveReturnMarket.swift. Pass CAREER_FOLDER UUID PLAYER_ID.
import Foundation
@testable import PersonnelCore

let args = CommandLine.arguments
let disk = CareerDisk(directory: URL(fileURLWithPath: args[1], isDirectory: true))
var career = try disk.load(UUID(uuidString: args[2])!)
let focus = Int(args[3])!
while let ledger = career.market, ledger.phase == .freeAgency, ledger.round <= 6,
      let player = ledger.freeAgents.first(where: { $0.id == focus }) {
    var observer = career
    observer.settleWaivers()
    let market = observer.market!
    let pool = market.freeAgents.sorted { $0.grade == $1.grade ? $0.id < $1.id : $0.grade > $1.grade }
    let names = Dictionary(uniqueKeysWithValues: pool.map { ($0.id, $0.name) })
    let plan = try observer.rivalMarketPlan(in: market, priority: pool, user: observer.userClub!, limit: 90)
    let playerPosition = player.position
    for search in plan.searches where search.position == playerPosition {
        let club = observer.clubs[search.club]
        let result = search.candidates.firstIndex { $0.playerID == focus }
        guard let result else { continue }
        let offer = search.candidates[result]
        guard let opening = try? observer.signingOpening(in: market, club: club, for: player, releasing: offer.releasing)
        else { continue }
        let capacity = observer.offerRoom(in: market, opening: opening, position: player.position, years: offer.deal.years)
        let earlier = search.candidates.prefix(result).compactMap { names[$0.playerID] }.joined(separator: ", ")
        print("round", market.round, club.name, "rank", result + 1, "openings", search.openings,
              "funded", offer.deal.fits(room: capacity), "offer", offer.deal.originalAnnual,
              "guarantee", offer.deal.guaranteed, "earlier", earlier)
    }
    try career.resolveMarketRound()
    if let deal = career.market?.signings?[focus] {
        print("signed round", market.round, career.clubs[deal.club].name, deal.terms.originalAnnual,
              "x", deal.terms.years, "guaranteed", deal.terms.guaranteed,
              "funded bidders", deal.reportedBidderCount, "reason", deal.reason)
    }
}
