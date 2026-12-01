// Run against a testable PersonnelCore build from e816fba. Pass a directory of careers
// created with replay_park_next_contract.py --save-opening, or a copy from a later round.
import Foundation
@testable import PersonnelCore

let disk = CareerDisk(directory: URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true))
guard let id = try disk.ids().first else { fatalError("The directory contains no career.") }
let game = try disk.load(id)
guard let market = game.market, market.phase == .freeAgency, let human = game.userClub,
      let player = market.freeAgents.first(where: { $0.id == 2909 && $0.name == "José Park" }) else {
    fatalError("Choose the saved spring while Park is a free agent.")
}

let priority = market.freeAgents.sorted { $0.grade == $1.grade ? $0.id < $1.id : $0.grade > $1.grade }
var observation = game
let plan = try observation.rivalMarketPlan(in: market, priority: priority, user: human, limit: 90)
print("Club\tProjected role\tEstimated annual\tYear-one room\tLowest acceptable guaranteed year\tWR search rank\tFirst WR")
for club in game.clubs where club.id != human {
    let value = game.scoutedContractValue(of: player, for: club.id)
    guard value.expectedRole >= 0.60 else { continue }
    let room = game.signingRoom(market, club: club, signing: .wr)
    let agent = game.agentEvaluation(of: player, for: club.id)
    let target = market.acceptanceTarget(for: agent)
    let one = Evaluation.leastExpensiveTerms(upTo: min(room, value.estimate), terms: { annual in
        try! Deal(annual: annual, years: 1, guaranteed: annual, shape: .even)
    }, accepted: {
        Evaluation.appeal(of: $0, to: player, club: club, value: agent) >= target
    })
    let search = plan.searches.first { $0.club == club.id && $0.position == .wr }
    let rank = search?.candidates.firstIndex { $0.playerID == player.id }
    let first = search?.candidates.first.flatMap { candidate in
        priority.first { $0.id == candidate.playerID }?.name
    }
    print(club.name, value.job, value.estimate, room, one.map { String($0.originalAnnual) } ?? "—",
          rank.map { String($0 + 1) } ?? "—", first ?? "—", separator: "\t")
}
