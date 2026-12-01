import Foundation
import PersonnelCore

struct Runner: Codable {
    let id: Int
    let name, club: String
    let age, carries, yards, touchdowns, firstDowns, catches: Int
}

struct Year: Codable {
    let year: Int
    var carries = 0, yards = 0, touchdowns = 0, otherWRRushes = 0
    var clubs = [String:Int](), receivers = [Runner]()
}

@inline(never)
func report(_ career: Career) -> Year {
    var current = Year(year: career.year)
    let people = career.currentPersonnel()
    for (id,line) in career.statistics {
        guard let file = career.playerHistory?[id]?.last(where: { $0.year == career.year }),
              file.position == .wr, line.rushes > 0 else { continue }
        let sweeps = line.rushUsage?.receiverSweeps
        guard file.line.rushUsage?.receiverSweeps == sweeps else { fatalError("Archive \(id) \(career.year)") }
        // A depleted backfield can use a listed WR at RB. Only the recorded sweep was this motion handoff.
        let runs = Array((line.rushUsage?.runs ?? [:]).values)
        precondition(runs.reduce(0) { $0 + $1.carries } == line.rushes)
        precondition(runs.reduce(0) { $0 + $1.yards } == line.rushYards)
        precondition(runs.reduce(0) { $0 + $1.touchdowns } == line.rushTD)
        current.otherWRRushes += line.rushes - (sweeps?.carries ?? 0)
        guard let sweeps else { continue }
        let club = career.clubs[file.club].name
        current.carries += sweeps.carries
        current.yards += sweeps.yards
        current.touchdowns += sweeps.touchdowns
        for (team,players) in career.teamStatistics ?? [:] {
            if let carries = players[id]?.rushUsage?.receiverSweeps?.carries, carries > 0 {
                current.clubs[career.clubs[team].name,default:0] += carries
            }
        }
        current.receivers.append(Runner(id:id, name:file.name ?? String(id),club:club,age:people[id]?.player.age ?? 0,
            carries:sweeps.carries,yards:sweeps.yards,touchdowns:sweeps.touchdowns,firstDowns:sweeps.firstDowns,catches:line.catches))
    }
    guard current.carries == current.clubs.values.reduce(0,+) else { fatalError("Club split \(current.year) \(current.carries), \(current.clubs)") }
    current.receivers.sort { $0.carries == $1.carries ? $0.id < $1.id : $0.carries > $1.carries }
    return current
}

@inline(never)
func offseason(_ career: inout Career) throws {
    try career.openRetention()
    if career.userClub == nil { try career.acceptJob(career.openings[0]) }
    let club = career.userClub!
    try career.openFreeAgency()
    for _ in 0..<6 { try career.resolveMarketRound() }
    try career.beginDraft()
    while career.market?.phase == .draft {
        let best = career.draft!.board.filter { $0.teamID == nil }.max {
            $0.report(observer: club).high < $1.report(observer: club).high
        }!
        try career.chooseProspect(best.id)
    }
    try career.completeCampRoster(for: club)
    try career.startNextSeason()
}
let seed = UInt64(CommandLine.arguments[1])!
let years = Int(CommandLine.arguments[2])!
var career = Career(seed: seed), seasons = [Year]()
try career.acceptJob(career.openings[0])
for season in 0..<years {
    for _ in 0..<22 { try career.advanceWeek() }
    seasons.append(report(career))
    if season + 1 < years { try offseason(&career) }
}
let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys]
print(String(decoding: try encoder.encode(seasons), as: UTF8.self))
