import Foundation
import PersonnelCore

// Screen prospective normal jobs for clubs whose incumbent coach actually uses receiver motion.
for value in CommandLine.arguments.dropFirst() {
    let seed = UInt64(value)!
    let career = Career(seed: seed)
    for club in career.openings {
        let team = career.weeklyPlan(for: club, against: (club + 1) % career.clubs.count).team
        let receivers = team.depth(at: .wr).prefix(5).map {
            "\($0.id) \($0.name) (speed \(Int($0.skills.speed)), awareness \(Int($0.skills.awareness)))"
        }
        print("\(seed) \(club) \(team.name) | \(team.plan.offense.rawValue) | \(receivers.joined(separator: ", "))")
    }
}
