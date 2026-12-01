import Foundation
import PersonnelCore

struct Observation: Decodable {
    let examples: [Example]
    struct Example: Decodable {
        let club, player: Int
        let expected: Bool
    }
}

func verify(folder: URL, checks: [Observation.Example]) throws {
    let disk = CareerDisk(directory: folder)
    guard let id = try disk.ids().first else { throw CocoaError(.fileReadNoSuchFile) }
    let game = try disk.load(id)
    for check in checks {
        precondition(game.wasOnRosterLastSeason(check.player, club: check.club) == check.expected,
                     "Incorrect roster history for player \(check.player), club \(check.club)")
    }
    print("\(folder.lastPathComponent) · \(checks.count) membership checks")
}

let directory = URL(fileURLWithPath: CommandLine.arguments[1])
let legacy = CommandLine.arguments.count == 3
let observation = legacy ? URL(fileURLWithPath: CommandLine.arguments[2]) : directory.appendingPathComponent("observations.json")
let checks = try JSONDecoder().decode(Observation.self, from: Data(contentsOf: observation)).examples
if legacy {
    try verify(folder: directory, checks: checks)
} else {
    for phase in ["review", "retention", "freeAgency", "pending", "following-season"] {
        try verify(folder: directory.appendingPathComponent(phase), checks: checks)
    }
}
