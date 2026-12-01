import Foundation
@testable import PersonnelCore

// The public row is read before the audit looks up the underlying skill. Each study starts
// from the same unstudied, hired-GM state. No extra visits are granted to a club.
let out = URL(fileURLWithPath: CommandLine.arguments[1])
let start = Int(CommandLine.arguments[2])!, end = Int(CommandLine.arguments[3])!
let header = "seed\tclub\tid\tname\tposition\trank\trole\tstudy\tskill\tlabel\tlow\thigh\ttruth\tgrade\treps\tweight\n"
try Data(header.utf8).write(to: out)
let stream = try FileHandle(forWritingTo: out)
_ = try stream.seekToEnd()
func measure(_ game: Career, i: Int, role: PlayerRole?, study: String, seed: Int) -> String {
    let p = game.draft!.board[i], club = game.userClub!
    let ratings = p.individualRatings(observer: club)
    return ratings.compactMap { read -> String? in
        guard let low = read.low, let high = read.high, let skill = PersonnelSkill(rawValue: read.id) else { return nil }
        let truth = p.athlete.skills[keyPath: skill.key]
        let sample = role.flatMap { p.assignment(for: $0)?.skillSample(for: skill).count } ?? 0
        return [String(seed), String(club), String(p.id), p.athlete.name, p.athlete.position.rawValue,
                String(p.publicRank ?? 0), role?.name ?? "", study, String(skill.rawValue), read.label,
                String(low), String(high), String(truth), String(p.athlete.grade), String(sample),
                p.visits.map { String($0.weight ?? 0) }.joined(separator: "/")].joined(separator: "\t") + "\n"
    }.joined()
}
for seed in start...end {
    var game = try Career.firstAppointment(seed: UInt64(seed))
    try game.acceptJob(game.openings.first!)
    let board = game.draft!.board
    var result = ""
    for i in board.indices {
        let p = board[i]
        for method: ScoutMethod in [.workout, .interview] {
            var trial = game
            try trial.scout(p.id, method: method)
            result += measure(trial, i: i, role: nil, study: method.rawValue, seed: seed)
        }
        for role in PlayerRole.options(at: p.athlete.position) where (p.assignment(for: role)?.reps ?? 0) > 0 {
            var trial = game
            try trial.scout(p.id, method: .film, roleName: role.name)
            result += measure(trial, i: i, role: role, study: "Film only", seed: seed)
            try trial.scout(p.id, method: .workout)
            try trial.scout(p.id, method: .interview)
            result += measure(trial, i: i, role: role, study: "All three", seed: seed)
        }
    }
    try stream.write(contentsOf: Data(result.utf8))
    print("Class", seed, board.count, "prospects")
}
try stream.close()
