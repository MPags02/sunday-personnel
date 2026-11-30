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
        let report = career.proScoutingReport(for: player, observer: club.id)
        rows.append(Sample(player: player.id, name: player.name, position: player.position.rawValue,
                           observer: club.id, scout: quality, snaps: snaps, grade: player.grade, estimated: report.assessment,
                           low: report.low, high: report.high))
    }
}
let encoder = JSONEncoder()
try encoder.encode(rows).write(to: URL(fileURLWithPath: CommandLine.arguments[2]))
