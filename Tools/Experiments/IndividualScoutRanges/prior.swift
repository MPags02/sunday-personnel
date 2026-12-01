import Foundation
@testable import PersonnelCore

// Re-evaluate priors against the same stored block/rush observations. Only the last column
// uses the underlying speed and only for measuring the resulting public range.
let dst = URL(fileURLWithPath: CommandLine.arguments[1])
let lo = Int(CommandLine.arguments[2])!, hi = Int(CommandLine.arguments[3])!
var text = "seed\tpid\tposition\tsample\tfilmCenter\tfilmWeight\tbase\tgrade\ttruth\n"
for seed in lo...hi {
    var career = try Career.firstAppointment(seed: UInt64(seed))
    let club = career.openings[0]
    try career.acceptJob(club)
    for p in career.draft!.board where [.og, .ot, .c, .dt].contains(p.athlete.position) {
        let role = PlayerRole.options(at: p.athlete.position)[p.athlete.position == .dt ? 0 : 1]
        guard let tape = p.assignment(for: role), tape.reps > 0 else { continue }
        var visit = career
        try visit.scout(p.id, method: .film, roleName: role.name)
        let observed = visit.draft!.board.first { $0.id == p.id }!.visits[0]
        let read = tape.reading(role: role, skill: .speed, staff: observed.weight!, observer: club, playerID: p.id)
        let mass = 10_000 * role.filmWeight(for: PersonnelSkill.speed.key) / read.variance
        let cells = [String(seed), String(p.id), p.athlete.position.rawValue, String(tape.reps), String(read.center),
                     String(mass), String(Evaluation.grade(p.athlete, observer: club)), String(p.athlete.grade),
                     String(p.athlete.skills.speed)]
        text += cells.joined(separator: "\t") + "\n"
    }
}
try text.write(to: dst, atomically: true, encoding: .utf8)
