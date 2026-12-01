import Foundation
@testable import PersonnelCore

// Read one recorded market round from a copy. The club's ordinary search uses its actual
// random state. Separate what the player would sign from the team's assessment and budget.
let root = URL(fileURLWithPath: CommandLine.arguments[1])
let disk = CareerDisk(directory: root)
var career = try disk.load(try disk.ids()[0])
let market = career.market!
let playerID = Int(CommandLine.arguments[2])!
let player = market.freeAgents.first { $0.id == playerID }!
let pool = market.freeAgents.sorted { $0.grade == $1.grade ? $0.id < $1.id : $0.grade > $1.grade }
var simulation = career
let plan = try simulation.rivalMarketPlan(in: market, priority: pool, user: career.userClub, limit: 90)
struct Call: Encodable {
    let club: String
    let returningPasser: String?
    let returningGrade: Double?
    let projectedGrade, expectedRole: Double
    let clubValue, agentValue, availableRoom: Int
    let affordableGuaranteedYear: Int?
    let madeInquiry, shortlisted: Bool
    let positionsPursued, quarterbacksPursued: [String]
    let plannedSalaries: [Int]?
    let plannedGuarantee: Int?
    let plannedAcceptedAlone: Bool?
    let plannedFitsAlone: Bool?
}
var rows: [Call] = []
for club in career.clubs where club.id != career.userClub {
    let grade = career.evaluation(of: player, for: club.id)
    let personal = career.agentEvaluation(of: player, for: club.id)
    let room = career.signingRoom(market, club: club, signing: .qb)
    let ceiling = min(grade.estimate, room)
    let deal = ceiling >= 750 ? Evaluation.leastExpensiveTerms(upTo: ceiling, terms: { salary in
        try! Deal(annual: salary, years: 1, guaranteed: salary, shape: .even)
    }, accepted: { terms in
        Evaluation.appeal(of: terms, to: player, club: club, value: personal) >= market.acceptanceTarget(for: personal)
    }) : nil
    let returning = club.depth(at: .qb) + (market.reserves?.injured[club.id] ?? []).filter { $0.position == .qb }
    let best = returning.map { ($0, career.evaluation(of: $0, for: club.id).projectedGrade) }.max { $0.1 < $1.1 }
    let searches = plan.searches.filter { $0.club == club.id }
    let passers = searches.filter { $0.position == .qb }.flatMap(\.candidates)
    let proposed = passers.first { $0.playerID == player.id }?.deal
    let names = Dictionary(uniqueKeysWithValues: pool.map { ($0.id, $0.name) })
    rows.append(Call(club: club.name, returningPasser: best?.0.name, returningGrade: best?.1,
                     projectedGrade: grade.projectedGrade, expectedRole: grade.expectedRole,
                     clubValue: grade.estimate, agentValue: personal.estimate, availableRoom: room,
                     affordableGuaranteedYear: deal?.originalAnnual,
                     madeInquiry: plan.inquiries[player.id]?.contains { $0.clubID == club.id } == true,
                     shortlisted: passers.contains { $0.playerID == player.id },
                     positionsPursued: searches.map { $0.position.rawValue },
                     quarterbacksPursued: passers.compactMap { names[$0.playerID] },
                     plannedSalaries: proposed?.salaries, plannedGuarantee: proposed?.guaranteed,
                     plannedAcceptedAlone: proposed.map { Evaluation.appeal(of: $0, to: player, club: club, value: personal) >= market.acceptanceTarget(for: personal) },
                     plannedFitsAlone: proposed.map { terms in
                         terms.fits(room: (0..<terms.years).map { career.signingRoom(market, club: club, signing: .qb, offset: $0) })
                     }))
}
let encoder = JSONEncoder()
encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
try encoder.encode(rows).write(to: URL(fileURLWithPath: CommandLine.arguments[3]))
