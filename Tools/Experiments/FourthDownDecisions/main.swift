import Foundation

struct Choice: Encodable {
    let quarter, seconds, spot, distance, margin: Int
    let choice: String
    let converted: Bool
}

struct Game: Encodable {
    let seed: UInt64
    let fixture, points: Int
    let fourthDowns: [Choice]
}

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
        var score = [home.id: 0, away.id: 0]
        var choices: [Choice] = []
        for play in book.events {
            guard play.quarter <= 4 else { break }
            let opponent = play.offenseID == home.id ? away.id : home.id
            let margin = score[play.offenseID, default: 0] - score[opponent, default: 0]
            score[home.id, default: 0] += play.points(for: home.id)
            score[away.id, default: 0] += play.points(for: away.id)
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
        FileHandle.standardOutput.write(try encoder.encode(Game(seed: seed, fixture: fixture.id,
                                                                points: book.homePoints + book.awayPoints, fourthDowns: choices)))
        FileHandle.standardOutput.write(Data([10]))
    }
}
