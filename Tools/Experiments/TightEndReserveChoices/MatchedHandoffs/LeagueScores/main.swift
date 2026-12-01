import Foundation
@testable import PersonnelCore

struct Job: Codable {
    let seed: UInt64
    let interview: Int
    let club: String?
}

struct League: Codable {
    let seed: UInt64
    let interview: Int
    let club: Int
    let games: [Fixture]
}

let inputs = CommandLine.arguments.dropFirst().dropLast()
let known = try inputs.flatMap { input in
    try JSONDecoder().decode([Job].self, from: Data(contentsOf: URL(fileURLWithPath: input)))
}
let fresh = (0..<48).map { index in
    Job(seed: UInt64(771301 + 163 * index), interview: index % 3 + 1, club: nil)
}
let file = URL(fileURLWithPath: CommandLine.arguments.last!)
FileManager.default.createFile(atPath: file.path, contents: nil)
let output = try FileHandle(forWritingTo: file)
defer { try? output.close() }
let encoder = JSONEncoder()
encoder.outputFormatting = .sortedKeys
for job in known + fresh {
    var career = Career(seed: job.seed)
    let club = career.openings[job.interview - 1]
    if let expected = job.club { precondition(career.clubs[club].name == expected) }
    try career.acceptJob(club)
    while career.week <= 18 { try career.advanceWeek() }
    let games = career.schedule.filter { $0.week <= 18 }.sorted { $0.id < $1.id }
    precondition(games.count == 272 && games.allSatisfy { $0.homeScore != nil && $0.awayScore != nil })
    precondition(career.clubs.allSatisfy { team in games.filter { $0.includes(team.id) }.count == 17 })
    let league = League(seed: job.seed, interview: job.interview, club: club, games: games)
    try output.write(contentsOf: encoder.encode(league))
    try output.write(contentsOf: Data([10]))
}
