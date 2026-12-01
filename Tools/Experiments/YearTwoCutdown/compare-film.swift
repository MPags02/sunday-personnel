import Foundation
@testable import PersonnelCore

// Re-apply the existing outside recruit's prior-film weight to players already under contract.
// This comparison changes no career. Each club gets the same budget, health, staff and camp snaps in both plans.
let directory = URL(fileURLWithPath: CommandLine.arguments[1])
let disk = CareerDisk(directory: directory)
let game = try disk.load(UUID(uuidString: CommandLine.arguments[2])!)
guard let market = game.market, market.phase == .camp else { fatalError("Expected a pre-approval camp save.") }
let camp = game.preseasonStatistics ?? [:]
for club in game.clubs {
    var adjustments: [Int: Double] = [:]
    for player in club.players {
        adjustments[player.id] = game.campReturnMerit(player, for: club, ledger: market)
    }
    let protected: Set<Int> = club.id == game.userClub ? (game.campProtected ?? []) : []
    var stock = try CampDepth(club: club, film: camp, protected: protected, returnMerit: adjustments)
    let actual = try stock.affordableRoster(for: club, ledger: market, protected: protected)
    for player in club.players {
        adjustments[player.id, default: 0] += 0.8 * CampDepth.filmAdjustment(market.lastSeason[player.id])
    }
    var past = try CampDepth(club: club, film: camp, protected: protected, returnMerit: adjustments)
    let withPrior = try past.affordableRoster(for: club, ledger: market, protected: protected)
    let changes = actual.symmetricDifference(withPrior)
    if !changes.isEmpty { print("Club", club.name, changes.count) }
    for player in club.players where changes.contains(player.id) {
        let prior = market.lastSeason[player.id]
        let value = 0.8 * CampDepth.filmAdjustment(prior)
        print(withPrior.contains(player.id) ? "Keep" : "Release", player.id, player.name, player.position.rawValue,
              "age", player.age, "prior", prior?.snaps ?? 0, "teams", prior?.specialSnaps.map(String.init) ?? "unrecorded",
              "preseason", camp[player.id]?.snaps ?? 0, "prior adjustment", String(format: "%.2f", value))
    }
}
