import Foundation
import PersonnelCore

struct Divergence: Encodable {
    let fixture, play, phase, seconds, spot, down, distance: Int
    let offense, opponent, back, receiver, oppositeCorner, weakerFirst, strongerFirst: String
    let weakerGain, strongerGain: Int
    let weakerFilm, strongerFilm: [String]
}

struct Calendar: Encodable {
    let seed: UInt64
    var games = 0, equalEvents = 0, fullGameMatches = 0
    var pairedRuns = 0, divergentRuns = 0, gainChanges = 0, firstContactChanges = 0
    var alignedCornerAffected = 0, receiverIdentified = 0
    var otherFirstDifferences = [String: Int]()
    var examples = [Divergence]()
}

func ordinary(_ p: PlayEvent, _ athletes: [Int: Athlete]) -> Bool {
    p.kind == .run && p.receiverMotion == nil && p.readOption == nil && p.sneak == nil &&
        p.carrierID.flatMap { athletes[$0]?.position } == .rb && p.runRead != nil
}

var calendars = [Calendar]()
for value in CommandLine.arguments.dropFirst() {
    let seed = UInt64(value)!
    var league = Career(seed: seed), result = Calendar(seed: seed)
    try league.acceptJob(league.openings[0])
    for fixture in league.schedule where fixture.week <= 18 {
        let home = league.weeklyPlan(for: fixture.home, against: fixture.away).team
        let away = league.weeklyPlan(for: fixture.away, against: fixture.home).team
        let athletes = Dictionary(uniqueKeysWithValues: (home.players + away.players).map { ($0.id, $0) })
        let wide = home.depth(at: .wr)[fixture.id % 2]
        let index = home.players.firstIndex { $0.id == wide.id }!
        var lighter = home, stronger = home
        lighter.players[index].skills.power = 50
        stronger.players[index].skills.power = 90
        let gameSeed = seed * 5141 + UInt64(fixture.id)
        var first = try FootballGame(home: lighter, away: away, seed: gameSeed)
        var second = try FootballGame(home: stronger, away: away, seed: gameSeed)
        result.games += 1
        while true {
            let a = first.advance(), b = second.advance()
            guard let a, let b else {
                precondition(a == nil && b == nil)
                result.fullGameMatches += 1
                break
            }
            let receiverSlot = a.offensiveUnit.firstIndex(of: wide.id)
            let matchedRun = (receiverSlot == 7 || receiverSlot == 8) &&
                a.offenseID == home.id && a.offenseID == b.offenseID &&
                a.carrierID == b.carrierID && a.offensiveUnit == b.offensiveUnit &&
                a.defensiveUnit == b.defensiveUnit && ordinary(a, athletes) && ordinary(b, athletes)
            if matchedRun { result.pairedRuns += 1 }
            if a == b { result.equalEvents += 1; continue }
            guard matchedRun, let slot = receiverSlot, let carrier = a.carrierID else {
                result.otherFirstDifferences[a.kind.rawValue + "/" + b.kind.rawValue, default: 0] += 1
                break
            }
            result.divergentRuns += 1
            let left = a.runRead?.firstContact?.defenderID, right = b.runRead?.firstContact?.defenderID
            let corner = a.defensiveUnit[slot]
            if a.yards != b.yards { result.gainChanges += 1 }
            if left != right { result.firstContactChanges += 1 }
            if left == corner || right == corner { result.alignedCornerAffected += 1 }
            func facts(_ play: PlayEvent) -> [String] {
                let film = play.film(name: { athletes[$0]?.name ?? "Uncharted" })
                return [film.result, play.detail] + (film.credits + film.chart).map { $0.line }
            }
            let leftFilm = facts(a), rightFilm = facts(b)
            if a.blockerID == wide.id || b.blockerID == wide.id ||
                (leftFilm + rightFilm).contains(where: { $0.contains(wide.name) }) { result.receiverIdentified += 1 }
            if result.examples.count < 12 && a.yards != b.yards && (left == corner || right == corner) {
                result.examples.append(Divergence(fixture: fixture.id, play: a.id, phase: a.quarter,
                    seconds: a.seconds, spot: a.spot, down: a.down, distance: a.toGo,
                    offense: home.name, opponent: away.name, back: athletes[carrier]!.name,
                    receiver: wide.name, oppositeCorner: athletes[corner]!.name,
                    weakerFirst: left.flatMap { athletes[$0]?.name } ?? "Uncharted",
                    strongerFirst: right.flatMap { athletes[$0]?.name } ?? "Uncharted",
                    weakerGain: a.yards, strongerGain: b.yards, weakerFilm: leftFilm, strongerFilm: rightFilm))
            }
            break
        }
    }
    calendars.append(result)
}
let encoder = JSONEncoder()
encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
FileHandle.standardOutput.write(try encoder.encode(calendars))
