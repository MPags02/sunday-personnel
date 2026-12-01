import Foundation
@testable import PersonnelCore

struct Trial: Codable {
    let seed, rank, collegePickups, collegeContacts, before, after, uncertainty: Int
    let name, takeaway: String
    let proPickups, proContacts, boughtReleases, sacksOnTeam: Int
}

let role = PlayerRole.backfieldProtection
let controls = Career(seed: 98_409)
let qb = controls.clubs[0].depth(at: .qb)[0]
let receiver = controls.clubs[0].depth(at: .wr)[0]
let tackle = controls.clubs[0].depth(at: .ot)[0]
let opponents = [2, 6, 11, 16, 21, 28].map { controls.clubs[$0].depth(at: .edge)[0] }
var trials: [Trial] = []
for seed in 78_201...78_224 {
    var game = Career(seed: UInt64(seed))
    let club = game.openings[0]
    try game.acceptJob(club)
    for prospect in game.draft!.board where prospect.athlete.position == .rb {
        let file = prospect.assignment(for: role)!
        var independentVisit = game
        let before = prospect.scoutingEstimate(observer: club, role: role)
        if file.reps > 0 { try independentVisit.scout(prospect.id, method: .film, roleName: role.name) }
        let seen = independentVisit.draft!.board.first { $0.id == prospect.id }!
        let after = seen.scoutingEstimate(observer: club, role: role)
        var sets = 0, contacts = 0, releases = 0, sacks = 0
        for (index, edge) in opponents.enumerated() {
            let duel = PassMatchup(quarterback: qb, receiver: receiver, outlet: prospect.athlete,
                                   protection: tackle.skills.edgeProtection(width: edge.style.vertical,
                                                                            speedAdvantage: edge.skills.speed - edge.skills.power),
                                   rush: edge.skills.edgeRush, coverage: 70, attack: .protected,
                                   shell: index.isMultiple(of: 2) ? .press : .quarters, yardsToGoal: 55, holdsOutlet: true)
            for draw in 0..<160 {
                let play = Passing.resolve(duel, seed: UInt64(9_000_001 + 379 * draw + 2_011 * index))
                let pickup = play.pickup!
                precondition(pickup.playerID == prospect.id)
                sets += 1
                if pickup.madeContact { contacts += 1 }
                if pickup.boughtRelease { releases += 1 }
                if play.result == .sacked { sacks += 1 }
            }
        }
        trials.append(Trial(seed: seed, rank: prospect.publicRank!, collegePickups: file.reps,
                            collegeContacts: file.wins, before: before.midpoint, after: after.midpoint,
                            uncertainty: after.uncertainty, name: prospect.athlete.name,
                            takeaway: seen.scoutingBrief(for: role, observer: club).takeaway,
                            proPickups: sets, proContacts: contacts, boughtReleases: releases, sacksOnTeam: sacks))
    }
}
let destination = URL(fileURLWithPath: CommandLine.arguments[1])
let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys]
try encoder.encode(trials).write(to: destination)
print("Passer", qb.name, "receiver", receiver.name, "tackle", tackle.name, "opponents", opponents.map(\.name))
for (read, group) in Dictionary(grouping: trials, by: \.takeaway).sorted(by: { $0.key < $1.key }) {
    print(read,group.count,"prospects",group.map(\.proContacts).reduce(0,+),"/",group.map(\.proPickups).reduce(0,+),
          "contacts;",group.map(\.boughtReleases).reduce(0,+),"bought releases;",group.map(\.sacksOnTeam).reduce(0,+),"team sacks")
}
