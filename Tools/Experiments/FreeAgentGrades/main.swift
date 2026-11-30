import Foundation
@testable import PersonnelCore

struct Sample: Codable {
    let player: Int
    let name: String
    let position: String
    let observer: Int
    let scout: Int
    let snaps: Int
    let grade: Int
    let estimated: Int
    let low: Int
    let high: Int
}

let directory = URL(fileURLWithPath: CommandLine.arguments[1])
let disk = CareerDisk(directory: directory)
guard let id = try disk.ids().first else { throw CocoaError(.fileReadCorruptFile) }
let career = try disk.load(id)
guard let market = career.market else { throw DealError.wrongPhase }
var rows: [Sample] = []
for club in career.clubs {
    let director = career.staffMember(.scouting, club: club.id)
    for player in market.freeAgents {
        let snaps = career.recentContractFilm(player.id).positionSnaps(at: player.position)
        let quality = (director?.evaluation ?? 65) + (director?.specialty == player.position ? 8 : 0)
        let estimate = career.staffGrade(of: player, for: club.id)
        let error = Evaluation.observationMargin(evidence: snaps, scoutQuality: quality)
        // Trial a likely interval around the scout's assessment, without reading the player's underlying grade.
        let radius = max(1, Int((0.85 * error).rounded()))
        rows.append(Sample(player: player.id, name: player.name, position: player.position.rawValue,
                           observer: club.id, scout: quality, snaps: snaps, grade: player.grade, estimated: estimate,
                           low: max(30, estimate - radius), high: min(99, estimate + radius)))
    }
}
let encoder = JSONEncoder()
try encoder.encode(rows).write(to: URL(fileURLWithPath: CommandLine.arguments[2]))
