import Foundation

struct StaffSeason: Encodable {
    let seed: UInt64
    let season: Int
    let newHeads: Int
    let changesWithNewHead: [String: Int]
    let changesWithSameHead: [String: Int]
    let regularSeasonClubGames: Int
    let regularSeasonPoints: Int
}

let roles: [StaffRole] = [.special, .development, .scouting, .medical]
let encoder = JSONEncoder()
encoder.outputFormatting = .sortedKeys
let careerID = UUID(uuidString: "00000000-0000-4000-8000-000000000398")!
for seed in CommandLine.arguments.dropFirst().compactMap(UInt64.init) {
    var career = Career(seed: seed, id: careerID)
    let user = career.openings[1]
    try career.acceptJob(user)
    career.staffOffice?.secureJob = true
    for season in 1...4 {
        while !career.seasonEnded { try career.advanceWeek() }
        guard let finish = career.history.last, let before = career.staffOffice else {
            fatalError("Missing a completed season or staff office")
        }
        try career.openRetention()
        guard let after = career.staffOffice else { fatalError("Missing the spring staff office") }
        precondition(career.userClub == user)
        var newHeads = 0
        var changesWithNewHead: [String: Int] = [:]
        var changesWithSameHead: [String: Int] = [:]
        for club in career.clubs.indices {
            let newHead = before.activeMember(.head, at: club)?.id != after.activeMember(.head, at: club)?.id
            if newHead && club != user { newHeads += 1 }
            for role in roles {
                precondition(after.staffs[club].filter { $0.role == role }.count == 1)
                guard let incumbent = before.activeMember(role, at: club),
                      let member = after.activeMember(role, at: club) else {
                    fatalError("Missing a support staff appointment")
                }
                guard incumbent.id != member.id else { continue }
                precondition(club != user)
                precondition(after.payroll(at: club) <= after.budgets[club])
                precondition(after.appointments?.contains {
                    $0.club == club && $0.year == finish.year && $0.role == role && $0.person == member.id
                } == true)
                if newHead {
                    changesWithNewHead[role.rawValue, default: 0] += 1
                } else {
                    changesWithSameHead[role.rawValue, default: 0] += 1
                    precondition(member.salary <= incumbent.salary)
                }
            }
        }
        let result = StaffSeason(seed: seed, season: season, newHeads: newHeads,
            changesWithNewHead: changesWithNewHead, changesWithSameHead: changesWithSameHead,
            regularSeasonClubGames: finish.standings.reduce(0) { $0 + $1.wins + $1.losses + $1.ties },
            regularSeasonPoints: finish.standings.reduce(0) { $0 + $1.pointsFor })
        print(String(decoding: try encoder.encode(result), as: UTF8.self))
        if season == 4 { break }
        try career.openFreeAgency()
        try career.resolveMarketRound()
        try career.beginDraft()
        while career.market?.phase == .draft {
            guard let board = career.draft, let choice = board.board.filter({ $0.teamID == nil }).max(by: {
                $0.report(observer: user).high < $1.report(observer: user).high
            }) else { fatalError("No eligible player for the user's draft pick") }
            try career.chooseProspect(choice.id)
        }
        try career.completeCampRoster(for: user)
        try career.startNextSeason()
    }
}
