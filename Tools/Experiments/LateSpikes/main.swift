import Foundation

struct Spikes: Encodable {
    var seconds = [Int]()
    var yardsToGoal = [Int]()
    var margin = [Int: Int]()
    var timeouts = [Int: Int]()
    var nextPlays = [String: Int]()
    var followsInBoundsSnap = 0
    var keepsDownSpotAndTime = 0

    mutating func record(_ play: PlayEvent, previous: PlayEvent?, next: PlayEvent?, margin: Int, timeouts: Int) {
        seconds.append(play.seconds)
        yardsToGoal.append(100 - play.spot)
        self.margin[margin, default: 0] += 1
        self.timeouts[timeouts, default: 0] += 1
        if let previous, previous.offenseID == play.offenseID, previous.quarter == play.quarter,
           previous.timeoutTeam == nil, previous.ranOutOfBounds != true, previous.injuredID == nil {
            followsInBoundsSnap += 1
        }
        if let next, next.offenseID == play.offenseID, next.quarter == play.quarter {
            nextPlays[next.kind.rawValue, default: 0] += 1
            if next.seconds == play.seconds - 1 && next.down == play.down + 1 && next.spot == play.spot {
                keepsDownSpotAndTime += 1
            }
        } else {
            nextPlays["period or possession ended", default: 0] += 1
        }
    }
}

struct SpikeCalendar: Encodable {
    let seed: UInt64
    var games = 0
    var totalPoints = 0
    var fixtureDigest: UInt64 = 0xcbf29ce484222325

    mutating func includeFixture(_ values: [Int]) {
        for value in values {
            fixtureDigest ^= UInt64(bitPattern: Int64(value))
            fixtureDigest = fixtureDigest &* 0x100000001b3
        }
    }
    var firstHalf = Spikes()
    var fourth = Spikes()

    mutating func record(_ game: GameRecord) {
        games += 1
        var points = [game.homeID: 0, game.awayID: 0]
        var timeouts = [game.homeID: 3, game.awayID: 3]
        var currentQuarter = 1
        for (index, play) in game.events.enumerated() {
            if play.quarter != currentQuarter {
                currentQuarter = play.quarter
                if currentQuarter == 3 { timeouts = [game.homeID: 3, game.awayID: 3] }
            }
            if play.spike == true && (play.quarter == 2 || play.quarter == 4) {
                let opponent = play.offenseID == game.homeID ? game.awayID : game.homeID
                let margin = points[play.offenseID, default: 0] - points[opponent, default: 0]
                let previous = index > 0 ? game.events[index - 1] : nil
                let next = index + 1 < game.events.count ? game.events[index + 1] : nil
                if play.quarter == 2 {
                    firstHalf.record(play, previous: previous, next: next, margin: margin, timeouts: timeouts[play.offenseID, default: 0])
                } else {
                    fourth.record(play, previous: previous, next: next, margin: margin, timeouts: timeouts[play.offenseID, default: 0])
                }
            }
            points[game.homeID, default: 0] += play.points(for: game.homeID)
            points[game.awayID, default: 0] += play.points(for: game.awayID)
            if let caller = play.timeoutTeam { timeouts[caller, default: 0] -= 1 }
        }
        precondition(points[game.homeID] == game.homePoints && points[game.awayID] == game.awayPoints)
        totalPoints += game.homePoints + game.awayPoints
    }
}

guard CommandLine.arguments.count == 2, let count = Int(CommandLine.arguments[1]), count > 0 else {
    fputs("Usage: late-spikes CALENDARS\n", stderr)
    exit(2)
}
let encoder = JSONEncoder()
encoder.outputFormatting = .sortedKeys
var reports = [SpikeCalendar]()
for index in 0..<count {
    let seed = 40_701 + UInt64(index) * 157
    let career = Career(seed: seed)
    var report = SpikeCalendar(seed: seed)
    for fixture in career.schedule where fixture.week <= 18 {
        let home = career.clubs[fixture.home], away = career.clubs[fixture.away]
        report.includeFixture([fixture.id, fixture.week, fixture.home, fixture.away, home.players.count]
                              + home.players.map(\.id) + [away.players.count] + away.players.map(\.id))
        var game = try FootballGame(home: home, away: away, seed: seed * 10_000 + UInt64(fixture.id))
        report.record(game.finish())
    }
    precondition(report.games == 272)
    reports.append(report)
}
FileHandle.standardOutput.write(try encoder.encode(reports))
