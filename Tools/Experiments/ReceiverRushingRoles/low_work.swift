import Foundation
import PersonnelCore

struct Receiver: Codable {
    let seed: UInt64
    let name: String
    let id, club, targets, routes, sweeps, otherRuns, blocks, snaps: Int
}
var out = [Receiver]()
for argument in CommandLine.arguments.dropFirst() {
    let seed = UInt64(argument)!
    var league = Career(seed: seed)
    try league.acceptJob(league.openings[0])
    while !league.seasonEnded { try league.advanceWeek() }
    let people = league.currentPersonnel()
    for (id, line) in league.statistics {
        guard let (person, club) = people[id], person.position == .wr else { continue }
        let runs = line.rushUsage?.receiverSweeps?.carries ?? 0
        let blocks = line.film?.assignments?.blocks ?? 0
        let routes = (line.film?.firstReads ?? 0) + (line.film?.assignments?.secondRoutes?.reads ?? 0)
        if line.targets == 0 && (runs > 0 || blocks > 0) {
            out.append(Receiver(seed: seed, name: person.name, id: id, club: club, targets: line.targets,
                routes: routes, sweeps: runs, otherRuns: line.rushes - runs, blocks: blocks, snaps: line.snaps))
        }
    }
}
let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
FileHandle.standardOutput.write(try encoder.encode(out.sorted { ($0.seed, $0.id) < ($1.seed, $1.id) }))
