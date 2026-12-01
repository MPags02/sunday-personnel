import Foundation
@testable import PersonnelCore

struct Readout: Codable, Equatable {
    let player, club: Int
    let name, gradeLabel, band: String
    let assessedGrade, role: Double
    let estimate, agentEstimate: Int
    let film: String
    let privateFindings: [String]
    let offer: Deal?
}

func checked(_ original: Career) throws -> [Readout] {
    var career = original
    let m = career.market!
    let targets = m.freeAgents.sorted { $0.grade == $1.grade ? $0.id < $1.id : $0.grade > $1.grade }
    let plan = try career.rivalMarketPlan(in: m, priority: targets, user: career.userClub, limit: 90)
    let observed = [3_026_164, 3_026_188, 3_026_004, 3_026_263]
    var output: [Readout] = []
    for playerID in observed {
        let player = targets.first { $0.id == playerID }!
        let review = career.priorSeasons(playerID).last { $0.development != nil }?.development
        for club in career.clubs {
            let s = career.proScoutingReport(for: player, observer: club.id)
            let v = career.evaluation(of: player, for: club.id)
            let personal = career.agentEvaluation(of: player, for: club.id)
            let privateFindings = review?.observations(at: player.position, observer: club.id) ?? []
            if review?.club != club.id { precondition(privateFindings.isEmpty) }
            let offered = plan.searches.first { $0.club == club.id && $0.position == player.position }?
                .candidates.first { $0.playerID == playerID }
            output.append(Readout(player: playerID, club: club.id, name: club.name, gradeLabel: s.gradeLabel,
                                  band: s.range, assessedGrade: v.projectedGrade, role: v.expectedRole,
                                  estimate: v.estimate, agentEstimate: personal.estimate, film: s.film,
                                  privateFindings: privateFindings, offer: offered?.deal))
        }
    }
    return output
}
let disk = CareerDisk(directory: URL(fileURLWithPath: CommandLine.arguments[1]))
let g = try disk.load(try disk.ids()[0])
let observations = try checked(g)
var differentFuture = g
differentFuture.developmentSeed = (g.developmentSeed ?? 0) ^ 0xa218ca3398ab253d
let alternate = try checked(differentFuture)
precondition(alternate == observations)
try JSONEncoder().encode(observations).write(to: URL(fileURLWithPath: CommandLine.arguments[2]))
