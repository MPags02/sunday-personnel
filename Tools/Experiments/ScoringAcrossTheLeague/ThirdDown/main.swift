import Foundation
@testable import PersonnelCore

struct Bucket: Codable {
    var attempts = 0, converted = 0, calledPass = 0, completion = 0, sack = 0, interception = 0
    var completedShort = 0, scramble = 0, rush = 0, kneel = 0, fumble = 0
    var yardsToGo = 0

    mutating func record(_ play: PlayEvent) {
        attempts += 1
        yardsToGo += play.toGo
        let success = play.firstDown || (play.scoringTeam == play.offenseID && play.points >= 6)
        if success { converted += 1 }
        if [.sack,.completion,.incompletion,.interception,.scramble].contains(play.kind) { calledPass += 1 }
        switch play.kind {
        case .completion:
            completion += 1
            if !success { completedShort += 1 }
        case .sack: sack += 1
        case .interception: interception += 1
        case .scramble: scramble += 1
        case .run: rush += 1
        case .kneel: kneel += 1
        case .fumble: fumble += 1
        default: break
        }
    }
}

struct Season: Codable {
    let seed: UInt64
    var games = 0
    var third = [String:Bucket]()
    var fourth = [String:Bucket]()
}

func distance(_ yards: Int) -> String {
    switch yards {
    case ...1: return "1 or less"
    case 2...3: return "2-3"
    case 4...6: return "4-6"
    case 7...10: return "7-10"
    default: return "11+"
    }
}

var seasons = [Season]()
for index in 0..<24 {
    let seed = UInt64(812471 + index*157)
    var game = Career(seed: seed)
    let club = game.openings[index % 3]
    try game.acceptJob(club)
    var result = Season(seed: seed)
    while game.week <= 18 {
        let scheduled = game.schedule.contains { $0.week == game.week && $0.includes(club) }
        try game.advanceWeek()
        guard scheduled, let book = game.latestGame else { continue }
        result.games += 1
        for play in book.events where ![.kickoff,.punt,.fieldGoal,.missedKick,.offensivePenalty,.defensivePenalty].contains(play.kind) {
            if play.down == 3 { result.third[distance(play.toGo),default:Bucket()].record(play) }
            if play.down == 4 { result.fourth[distance(play.toGo),default:Bucket()].record(play) }
        }
    }
    precondition(result.games == 17)
    seasons.append(result)
}
let encoder = JSONEncoder()
encoder.outputFormatting = .sortedKeys
try encoder.encode(seasons).write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
