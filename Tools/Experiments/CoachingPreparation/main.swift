import Foundation

private struct Decisions: Encodable {
    var plays = 0, go = 0, kicks = 0, punts = 0
    var fourthQuarterPlays = 0, fourthQuarterGo = 0
    var shortPlays = 0, shortGo = 0, converted = 0
    var attempts = 0, sacks = 0
}

private struct Game: Encodable {
    let seed: UInt64
    let id, week, home, away, homePoints, awayPoints: Int
    let homeFamiliarity, awayFamiliarity: Double
    let homeDelegates, awayDelegates: Bool
    let decisions: Decisions
}

enum CoachingReplay {
    static var seed: UInt64 = 0
    static var games = 0
    static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return encoder
    }()

    static func record(_ record: GameRecord, fixture: Fixture, home: StaffPlan, away: StaffPlan,
                       homeDelegates: Bool, awayDelegates: Bool) {
        guard (1...18).contains(fixture.week) else { return }
        var decisions = Decisions()
        for event in record.events where event.quarter <= 4 {
            guard event.down == 4, event.toGo > 0, event.spike != true, event.declinedHoldingOn == nil else { continue }
            let goes: Bool
            switch event.kind {
            case .punt: decisions.punts += 1; goes = false
            case .fieldGoal, .missedKick: decisions.kicks += 1; goes = false
            case .run, .completion, .incompletion, .interception, .sack, .scramble, .fumble:
                decisions.go += 1
                goes = true
                if event.firstDown || (event.points >= 6 && event.scoringTeam == event.offenseID) {
                    decisions.converted += 1
                }
            default: continue
            }
            decisions.plays += 1
            if event.quarter == 4 {
                decisions.fourthQuarterPlays += 1
                if goes { decisions.fourthQuarterGo += 1 }
            }
            if event.toGo <= 2 {
                decisions.shortPlays += 1
                if goes { decisions.shortGo += 1 }
            }
        }
        for player in record.players.values {
            decisions.attempts += player.attempts
            decisions.sacks += player.sacksTaken
        }
        let row = Game(seed: seed, id: fixture.id, week: fixture.week, home: fixture.home, away: fixture.away,
                       homePoints: record.homePoints, awayPoints: record.awayPoints,
                       homeFamiliarity: home.offensiveFamiliarity ?? 1, awayFamiliarity: away.offensiveFamiliarity ?? 1,
                       homeDelegates: homeDelegates, awayDelegates: awayDelegates, decisions: decisions)
        let line = try! encoder.encode(row)
        FileHandle.standardOutput.write(line)
        FileHandle.standardOutput.write(Data([10]))
        games += 1
    }
}

let arguments = CommandLine.arguments.dropFirst()
guard !arguments.isEmpty else { fatalError("Supply one or more career seeds") }
for argument in arguments {
    guard let seed = UInt64(argument) else { fatalError("Invalid career seed: \(argument)") }
    var career = Career(seed: seed)
    try career.acceptJob(career.openings[0])
    career.staffOffice?.secureJob = true
    // Install a different offense at eight clubs. Both arms start with identical jobs, schemes and rosters.
    for club in career.clubs.indices where club.isMultiple(of: 4) {
        guard let caller = career.staffOffice?.offensiveCaller(at: club),
              let slot = career.staffOffice?.staffs[club].firstIndex(where: { $0.id == caller.id }),
              let scheme = Attack.allCases.first(where: { $0 != career.clubs[club].plan.offense }) else {
            fatalError("Missing starting staff or alternate scheme at club \(club)")
        }
        career.staffOffice?.staffs[club][slot].attack = scheme
        career.refreshScheme(club)
        guard (career.clubs[club].plan.offensiveFamiliarity ?? 1) < 1 else {
            fatalError("The scheme change did not create an installation")
        }
    }
    CoachingReplay.seed = seed
    CoachingReplay.games = 0
    while career.week <= 18 { try career.advanceWeek() }
    guard CoachingReplay.games == 272 else { fatalError("Expected 272 matched regular-season games") }
}
