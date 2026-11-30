import Foundation
@testable import PersonnelCore

// Use each branch's real weekly health and depth. Compare both branches against the same opponent.
func previousGame(_ path: String) throws -> Career {
    let disk = CareerDisk(directory: URL(fileURLWithPath: path))
    return try disk.load(disk.ids()[0])
}

func beforeKickoff(_ calendar: Career) throws -> Career {
    var week = calendar
    week.settleWaivers()
    let invitations = week.openingPracticeRecruitment ? try week.fillRivalPracticeSquads() : []
    let hasOpening = try week.prepareRivalRosters()
    if week.week.isMultiple(of: 2) && week.week <= 9 { week.runTradeDesk() }
    if hasOpening || week.dueForUpgradeReview || week.market?.offers.isEmpty == false {
        try week.resolveMarketRound(settlingWaivers: false)
    }
    try week.finishPracticeInvitations(invitations)
    if week.week == 9 { week.reviewRivalQuarterbackRooms() }
    return week
}

func replaceRoom(in original: GameClub, from alternative: GameClub, positions: Set<Position>) -> GameClub {
    var team = original
    let openings = original.players.filter { positions.contains($0.position) }.count
    team.players.removeAll { positions.contains($0.position) }
    let rooms = Position.allCases.filter { positions.contains($0) }
    let shared = rooms.flatMap { position in
        alternative.depth(at: position).prefix(original.depth(at: position).count)
    }
    team.players += shared
    if shared.count < openings {
        let extras = rooms.flatMap { position in
            alternative.depth(at: position).dropFirst(original.depth(at: position).count)
        }
        team.players += extras.prefix(openings - shared.count)
    }
    precondition(team.players.count <= original.players.count)
    precondition(Set(team.players.map(\.id)).count == team.players.count)
    return team
}

let args = CommandLine.arguments
guard args.count == 4, let sampleCount = Int(args[3]), sampleCount > 0 else {
    fatalError("Pass two post-Week-1 save directories and a positive paired seed count")
}
var original = try previousGame(args[1])
var alternative = try previousGame(args[2])
precondition(original.year == 2043 && original.week == 2 && alternative.year == original.year && alternative.week == original.week)
let clubID = 5
while original.year == 2043 && original.week <= 18 {
    if let fixture = original.matchup(for: clubID) {
        let home = fixture.home == clubID
        let opponentID = home ? fixture.away : fixture.home
        let baseline = try beforeKickoff(original)
        let changed = try beforeKickoff(alternative)
        let team = baseline.weeklyPlan(for: clubID, against: opponentID).team
        let opponent = baseline.weeklyPlan(for: opponentID, against: clubID).team
        var next = changed.weeklyPlan(for: clubID, against: opponentID).team
        next.plan = team.plan
        let branches = [
            ("original", team),
            ("safety", replaceRoom(in: team, from: next, positions: [.s])),
            ("linebacker", replaceRoom(in: team, from: next, positions: [.lb])),
            ("both", replaceRoom(in: team, from: next, positions: [.s, .lb])),
            ("whole", next)
        ]
        let opposingIDs = Set(opponent.players.map(\.id))
        for (label, trial) in branches {
            guard trial.players.allSatisfy({ !opposingIDs.contains($0.id) }) else {
                print("Excluded", fixture.week, label, "a player appears for both clubs", separator: "\t")
                continue
            }
            var margin = 0
            for i in 0..<sampleCount {
                let seed = UInt64(fixture.id + 1) &* 0x37de4cbcd9bb40e1 ^ (UInt64(i + 1) &* 0x94d049bb133111eb)
                var game = try FootballGame(home: home ? trial : opponent, away: home ? opponent : trial, seed: seed)
                let book = game.finish()
                let difference = book.homePoints - book.awayPoints
                margin += home ? difference : -difference
            }
            print("Fixture", fixture.week, label, sampleCount, margin, trial.players.count, separator: "\t")
        }
    }
    try original.advanceWeek()
    try alternative.advanceWeek()
}
