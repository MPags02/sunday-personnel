import Foundation
@testable import PersonnelCore

// Pass the folder containing <year>-retention subdirectories from the same career.
let root = URL(fileURLWithPath: CommandLine.arguments[1])
for completedYear in 2026...2036 {
    let location = root.appendingPathComponent("\(completedYear)-retention")
    let disk = CareerDisk(directory: location)
    guard let careerID = try disk.ids().first else { continue }
    let career = try disk.load(careerID)
    guard let market = career.market else { continue }
    for club in career.clubs {
        for player in club.players where player.position == .p || player.position == .k {
            guard market.rights[player.id] == club.id else { continue }
            let view = career.evaluation(of: player, for: club.id, extensionMarket: market)
            let agent = career.agentEvaluation(of: player, for: club.id, extensionMarket: market)
            let fields = [
                String(completedYear + 1), String(club.id), String(player.id), player.name,
                player.position.rawValue, String(format: "%.3f", view.projectedGrade),
                String(format: "%.3f", view.expectedRole), String(view.estimate),
                String(agent.estimate), String(market.tagPrice(player, clubs: career.clubs)),
                String(market.contracts[player.id]?.originalAnnual ?? 0)
            ]
            print(fields.joined(separator: "\t"))
        }
    }
}
