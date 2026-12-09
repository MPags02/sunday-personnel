import Foundation
#if !CAREER_REPLAY
import PersonnelCore
#endif

struct Choice: Encodable {
    let quarter, seconds, spot, distance, margin: Int
    let choice: String
    let converted: Bool
}

struct Game: Encodable {
    let seed: UInt64
    let fixture, points: Int
    var season: Int?
    let fourthDowns: [Choice]
}

func choices(in book: GameRecord, home: Int, away: Int) -> [Choice] {
    var score = [home: 0, away: 0]
    var choices: [Choice] = []
    for play in book.events {
        guard play.quarter <= 4 else { break }
        let opponent = play.offenseID == home ? away : home
        let margin = score[play.offenseID, default: 0] - score[opponent, default: 0]
        if let scored = play.scoringTeam { score[scored, default: 0] += play.points }
        guard play.down == 4, play.toGo > 0, play.spike != true, play.declinedHoldingOn == nil else { continue }
        let action: String
        switch play.kind {
        case .punt: action = "punt"
        case .fieldGoal, .missedKick: action = "kick"
        case .run, .completion, .incompletion, .interception, .sack, .scramble, .fumble: action = "go"
        default: continue
        }
        let converted = play.firstDown || (play.points >= 6 && play.scoringTeam == play.offenseID)
        choices.append(Choice(quarter: play.quarter, seconds: play.seconds, spot: play.spot,
                              distance: play.toGo, margin: margin, choice: action, converted: converted))
    }
    return choices
}

#if CAREER_REPLAY
enum SettledFourthDownReplay {
    static var seed: UInt64 = 0
    static var season = 0
    static var games = 0
    static let encoder = JSONEncoder()

    static func record(_ book: GameRecord, fixture: Int, home: Int, away: Int) {
        let game = Game(seed: seed, fixture: fixture, points: book.homePoints + book.awayPoints, season: season,
                        fourthDowns: choices(in: book, home: home, away: away))
        FileHandle.standardOutput.write(try! encoder.encode(game))
        FileHandle.standardOutput.write(Data([10]))
        games += 1
    }
}

let seeds = CommandLine.arguments.dropFirst().compactMap(UInt64.init)
precondition(!seeds.isEmpty && seeds.count == CommandLine.arguments.count - 1)
for seed in seeds {
    var career = Career(seed: seed)
    let club = career.openings[1]
    try career.acceptJob(club)
    career.staffOffice?.secureJob = true
    SettledFourthDownReplay.seed = seed
    for season in 1...4 {
        SettledFourthDownReplay.season = season
        SettledFourthDownReplay.games = 0
        for _ in 1...22 { try career.advanceWeek() }
        precondition(SettledFourthDownReplay.games == 272 && career.history.count == season)
        if season == 4 { break }
        try career.openRetention()
        try career.openFreeAgency()
        try career.resolveMarketRound()
        try career.beginDraft()
        while career.market?.phase == .draft {
            guard let player = career.draft?.board.filter({ $0.teamID == nil }).max(by: {
                $0.report(observer: club).high < $1.report(observer: club).high
            }) else { fatalError("No eligible draft pick") }
            try career.chooseProspect(player.id)
        }
        try career.completeCampRoster(for: club)
        try career.startNextSeason()
    }
}
#else
let args = CommandLine.arguments
guard args.count == 3, let first = UInt64(args[1]), let seasons = Int(args[2]), seasons > 0 else {
    fputs("Usage: fourth-down-study FIRST_SEED SEASONS\n", stderr)
    exit(2)
}

let encoder = JSONEncoder()
for year in 0..<seasons {
    let seed = first &+ 157 &* UInt64(year)
    let league = Career(seed: seed)
    for fixture in league.schedule.sorted(by: { $0.id < $1.id }) {
        let home = league.weeklyPlan(for: fixture.home, against: fixture.away).team
        let away = league.weeklyPlan(for: fixture.away, against: fixture.home).team
        var game = try FootballGame(home: home, away: away, seed: seed &* 10_000 &+ UInt64(fixture.id))
        let book = game.finish()
        let recorded = choices(in: book, home: home.id, away: away.id)
        FileHandle.standardOutput.write(try encoder.encode(Game(seed: seed, fixture: fixture.id,
                                                                points: book.homePoints + book.awayPoints, fourthDowns: recorded)))
        FileHandle.standardOutput.write(Data([10]))
    }
}
#endif
