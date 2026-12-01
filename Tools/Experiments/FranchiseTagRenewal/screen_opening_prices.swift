import Foundation
@testable import PersonnelCore

func load(from root: String, season: Int, phase: String) throws -> Career {
    let disk = CareerDisk(directory: URL(fileURLWithPath: root).appendingPathComponent("\(season)-\(phase)"))
    return try disk.load(try disk.ids()[0])
}
let root = CommandLine.arguments[1]
let last = CommandLine.arguments.count > 2 ? Int(CommandLine.arguments[2])! : 2037
for year in 2027...last {
    let before = try load(from: root, season: year-1, phase: "retention")
    let after = try load(from: root, season: year, phase: "review")
    let market = before.market!
    for (club, id) in (after.market?.taggedPlayers ?? [:]).sorted(by: { $0.key < $1.key }) {
        guard let player = before.clubs[club].players.first(where: { $0.id == id }), market.rights[id] == club,
              let tender = after.market?.contracts[id]?.originalAnnual else { continue }
        let quote = market.tagPrice(player, clubs: before.clubs)
        guard tender == quote else { print("different wage",year,club,id,tender,quote);continue }
        let team = before.clubs[club], value = before.evaluation(of: player, for: club, extensionMarket: market)
        let personal = before.agentEvaluation(of: player, for: club, extensionMarket: market)
        // Two observable anchors, before the team gives up its right to negotiate.
        let last = market.contracts[id]!.originalAnnual, fair = max(750,value.estimate)
        let threshold = Double(personal.estimate) * 1.02
        let full = try Deal(annual:fair, years:1, guaranteed:fair, shape:.even)
        let previous = try Deal(annual:max(750,last), years:1, guaranteed:max(750,last), shape:.even)
        let score = Evaluation.appeal(of:full,to:player,club:team,value:personal)
        let oldScore = Evaluation.appeal(of:previous,to:player,club:team,value:personal)
        let room=before.signingRoom(market,club:team,signing:player.position)
        print([String(year),String(club),String(id),player.name,player.position.rawValue,String(tender),String(last),String(fair),String(personal.estimate),String(Int(threshold.rounded())),String(Int(score.rounded())),String(Int(oldScore.rounded())),String(room)].joined(separator:"\t"))
    }
}
