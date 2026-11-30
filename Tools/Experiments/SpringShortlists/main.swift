import Foundation
@testable import PersonnelCore

struct ClubView: Codable {
    let club: String
    let assessment: Double
    let expectedUsage: Double
    let annualEstimate: Int
    let protectedCapRoom: Int
    let cheapestAcceptableYear: Int?
    let incumbent: String?
    let incumbentAssessment: Double?
    let searchRank: Int?
    let offeredAnnual: Int?
    let offerAppeal: Double?
    let acceptanceTarget: Double
    let firstChoice: String?
}
struct PlayerView: Codable {
    let name: String
    let weeksOut: Int
    let clubs: [ClubView]
}
struct RoundView: Codable {
    let round: Int
    let subjects: [PlayerView]
    let signedPlayers: [String]
    let signedIDs: [Int]
}

let disk = CareerDisk(directory: URL(fileURLWithPath: CommandLine.arguments[1]))
guard let id = try disk.ids().first else { throw CocoaError(.fileReadCorruptFile) }
var game = try disk.load(id)
let ids = Set(CommandLine.arguments.dropFirst(3).compactMap(Int.init))
guard let opening = game.market, opening.phase == .freeAgency, !ids.isEmpty, game.userClub != nil else { throw DealError.wrongPhase }
let subjectsAtOpening = opening.freeAgents.filter { ids.contains($0.id) }
guard subjectsAtOpening.count == ids.count else { throw DealError.notEligible }
let positions = Set(subjectsAtOpening.map(\.position))
var observed: [RoundView] = []
while game.market!.round <= 6 {
    var preview = game
    preview.settleWaivers()
    let m = preview.market!
    let pool = m.freeAgents.sorted { $0.grade == $1.grade ? $0.id < $1.id : $0.grade > $1.grade }
    let user = preview.userClub!
    let plan = try preview.rivalMarketPlan(in: m, priority: pool, user: user, limit: 90)
    var subjects: [PlayerView] = []
    for player in pool where ids.contains(player.id) {
        var clubs: [ClubView] = []
        for club in preview.clubs where club.id != user {
            let value = preview.evaluation(of: player, for: club.id)
            let incumbent = club.depth(at: player.position).first
            let search = plan.searches.first { $0.club == club.id && $0.position == player.position }
            let position = search?.candidates.firstIndex { $0.playerID == player.id }
            let offer = position.flatMap { search?.candidates[$0] }
            let room = preview.signingRoom(m, club: club, signing: player.position)
            let target = m.acceptanceTarget(for: value)
            let bridge = Evaluation.leastExpensiveTerms(upTo: min(room, value.estimate), terms: { price in
                try! Deal(annual: price, years: 1, guaranteed: price, shape: .even)
            }, accepted: { terms in
                Evaluation.appeal(of: terms, to: player, club: club, value: value) >= target
            })
            clubs.append(ClubView(club: club.name, assessment: value.projectedGrade,
                       expectedUsage: value.expectedRole, annualEstimate: value.estimate,
                       protectedCapRoom: room, cheapestAcceptableYear: bridge?.originalAnnual,
                       incumbent: incumbent?.name, incumbentAssessment: incumbent.map { preview.evaluation(of: $0, for: club.id).projectedGrade },
                       searchRank: position.map { $0 + 1 }, offeredAnnual: offer?.deal.originalAnnual,
                       offerAppeal: offer.map { Evaluation.appeal(of: $0.deal, to: player, club: club, value: value) },
                       acceptanceTarget: target,
                       firstChoice: search?.candidates.first.flatMap { bid in pool.first { $0.id == bid.playerID }?.name }))
        }
        subjects.append(PlayerView(name: player.name, weeksOut: player.weeksOut, clubs: clubs))
    }
    try game.resolveMarketRound()
    let signed = game.market!.lastBiddingRound!.entries.filter { positions.contains($0.player.position) && $0.signing != nil }
    observed.append(RoundView(round: m.round, subjects: subjects, signedPlayers: signed.map { $0.player.name }, signedIDs: signed.map { $0.player.id }))
}
let encoder = JSONEncoder()
encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
try encoder.encode(observed).write(to: URL(fileURLWithPath: CommandLine.arguments[2]))
