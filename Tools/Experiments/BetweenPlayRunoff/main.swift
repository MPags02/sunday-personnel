import Foundation
import PersonnelCore

struct Play: Encodable {
    let quarter, seconds, offense, points: Int
    let kind: String
    let boundary, stopped, endsDrive: Bool

    init(_ event: PlayEvent) {
        quarter = event.quarter
        seconds = event.seconds
        offense = event.offenseID
        points = event.scoringTeam == event.offenseID ? event.points : -event.points
        kind = event.kind.rawValue
        boundary = event.ranOutOfBounds == true || event.contactFumble?.outOfBounds == true
        stopped = event.timeoutTeam != nil || event.twoMinuteWarningClock != nil || event.injuredID != nil
        endsDrive = event.kind == .punt || event.kind == .fieldGoal || event.kind == .missedKick
            || event.kind == .interception || event.contactFumble?.lost == true || event.points > 0
    }
}

struct Game: Encodable {
    let rosterSeed: UInt64
    let fixture, home, away, homePoints, awayPoints: Int
    let plays: [Play]
}

let arguments = CommandLine.arguments
guard arguments.count == 3, let firstSeed = UInt64(arguments[1]),
      let seasonCount = Int(arguments[2]), seasonCount > 0 else {
    fputs("Usage: game-timing FIRST_SEED SEASONS\n", stderr)
    exit(2)
}
let encode = JSONEncoder()
for season in 0..<seasonCount {
    let rosterSeed = firstSeed &+ 157 &* UInt64(season)
    let career = Career(seed: rosterSeed)
    for fixture in career.schedule.sorted(by: { $0.id < $1.id }) {
        let seed = rosterSeed &* 10_000 &+ UInt64(fixture.id)
        var game = try FootballGame(home: career.clubs[fixture.home], away: career.clubs[fixture.away], seed: seed)
        let record = game.finish()
        let row = Game(rosterSeed: rosterSeed, fixture: fixture.id, home: fixture.home, away: fixture.away,
                       homePoints: record.homePoints, awayPoints: record.awayPoints,
                       plays: record.events.map(Play.init))
        FileHandle.standardOutput.write(try encode.encode(row))
        FileHandle.standardOutput.write(Data([10]))
    }
}
