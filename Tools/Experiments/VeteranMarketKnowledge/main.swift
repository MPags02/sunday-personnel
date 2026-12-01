import Foundation
@testable import PersonnelCore

// Compare the same player's file at every club, with identical scout quality for the scheme comparison.
// Usage: market-knowledge <directory holding one saved career> <output.json>
struct Opinion: Encodable {
    let club: Int
    let grade: String
    let known: Bool
    let matchingSnaps: Int
    let widthWithEqualScouts: Int
}

struct Veteran: Encodable {
    let id: Int
    let name: String
    let position: String
    let actualGrade: Int
    let recentSnaps: Int
    let opinions: [Opinion]
}

let directory = URL(fileURLWithPath: CommandLine.arguments[1])
let disk = CareerDisk(directory: directory)
let saves = try disk.ids()
precondition(saves.count == 1)
let career = try disk.load(saves[0])
let players: [Veteran] = (career.market?.freeAgents ?? []).map { player in
    let opinions = career.clubs.map { club in
        let report = career.proScoutingReport(for: player, observer: club.id)
        let equal = career.proScoutingReport(for: player, observer: club.id, quality: 65)
        if report.lastSeasonTeammate {
            precondition(report.low == player.grade && report.high == player.grade && report.range == String(player.grade))
            precondition(equal.low == equal.high)
        } else {
            precondition(report.low < report.high && equal.low < equal.high)
        }
        return Opinion(club: club.id, grade: report.range, known: report.lastSeasonTeammate,
                       matchingSnaps: report.matchingSnaps, widthWithEqualScouts: equal.high - equal.low)
    }
    return Veteran(id: player.id, name: player.name, position: player.position.rawValue, actualGrade: player.grade,
                   recentSnaps: career.recentContractFilm(player.id).positionSnaps(at: player.position), opinions: opinions)
}
try JSONEncoder().encode(players).write(to: URL(fileURLWithPath: CommandLine.arguments[2]))
