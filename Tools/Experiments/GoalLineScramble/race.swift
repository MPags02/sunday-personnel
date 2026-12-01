import Foundation
@testable import PersonnelCore

struct RaceCounts: Codable {
    var runs = 0, possibleEarlier = 0, hadScored = 0, changed = 0, scoresPrevented = 0
    var creditedSafety = 0, slides = 0, exits = 0, stillScored = 0, originalFinishKept = 0
}
struct RaceSeason: Codable {
    var games = 0, points = 0, drops = 0, pressure = 0, sacks = 0, sackYards = 0
    var sameDecisions = 0, ineligibleUnchanged = 0, changedOutsideRace = 0
    var counts = [String:RaceCounts](), field = [String:[Int]](), witnesses = [String]()
}

func group(_ goal: Int) -> String {
    if goal <= 5 { return "1-5" }
    if goal <= 10 { return "6-10" }
    return goal <= 17 ? "11-17" : "18+"
}
var output = [Int:RaceSeason]()
for calendar in CommandLine.arguments.dropFirst(2).compactMap(Int.init) {
    let league = Career(seed: UInt64(calendar))
    var counts = RaceSeason()
    for fixture in league.schedule {
        var game = try FootballGame(home: league.clubs[fixture.home], away: league.clubs[fixture.away],
                                    seed: UInt64(calendar*1000+fixture.id))
        var calls = [Int:(PassMatchup,UInt64)]()
        game.observePass = { _,id,m,seed in calls[id] = (m,seed) }
        let book = game.finish()
        counts.games += 1
        counts.points += book.homePoints+book.awayPoints
        for play in book.events {
            guard let pass = play.pass, let (match,seed) = calls[play.id] else { continue }
            counts.drops += 1
            if pass.pressured { counts.pressure += 1 }
            if pass.result == .sacked { counts.sacks += 1; counts.sackYards -= play.yards }
            guard pass.result == .scrambled, let lane = pass.scrambleLane else { continue }
            let current = Passing.resolve(match,seed:seed)
            let goal = match.yardsToGoal
            let name = pass.pressured ? "pressure" : "clean"
            let tag = name + " " + group(goal)
            counts.field[tag,default:[0,0,0]][0] += 1
            counts.field[tag,default:[0,0,0]][1] += play.yards >= goal ? 1 : 0
            counts.field[tag,default:[0,0,0]][2] += play.yards
            let cover = lane == .edge ? match.scrambleSupport?.edge : match.scrambleSupport?.middle
            let high = match.highSafeties.first {
                $0.id != match.duties?.short.id && $0.id != match.duties?.outlet.id && $0.id != match.blitz?.rusher.id
            }
            let depth = pass.cleanPocketRunDepth ?? ThrowGeometry.pocket(airYards:0, alignment:.slot,
                releaseTime:Passing.releaseTime(match.quarterback,window:pass.routeTime), seed:seed).depthBehindLine
            var finishingDraw = RandomSource(seed:seed ^ 0x2c1d9aa97d438a33)
            _ = finishingDraw.unit()
            let firstHeld = cover.map { finishingDraw.unit() >= chance(0.28 +
                (match.quarterback.skills.speed - $0.skills.speed)*0.005 + (lane == .edge ? 0.065 : 0)) } ?? false
            var original = match
            if firstHeld {
                // The previous finish never went to the safety once the underneath marker held.
                // This field is read only after the quarterback has chosen to run.
                original.highSafeties = []
            }
            let before = Passing.resolve(original,seed:seed)
            precondition(before.result == current.result && before.pressured == current.pressured &&
                         before.actionTime == current.actionTime && before.scrambleLane == current.scrambleLane)
            counts.sameDecisions += 1
            counts.counts[name,default:RaceCounts()].runs += 1
            guard firstHeld, let safety = high, let stop = GoalLineScramblePursuit(
                matchup:match, lane:lane, qbDepth:depth, firstRead:pass.lookedDeep ? match.duties?.deep : match.duties?.short,
                firstDeep:pass.lookedDeep, cover:cover, safety:safety, seed:seed)?.high, stop<before.yards else {
                if before == current { counts.ineligibleUnchanged += 1 }
                else { counts.changedOutsideRace += 1 }
                continue
            }
            counts.counts[name,default:RaceCounts()].possibleEarlier += 1
            if before.yards >= goal { counts.counts[name,default:RaceCounts()].hadScored += 1 }
            if before == current {
                counts.counts[name,default:RaceCounts()].originalFinishKept += 1
            } else {
                counts.counts[name,default:RaceCounts()].changed += 1
                if current.scrambleSlide == true { counts.counts[name,default:RaceCounts()].slides += 1 }
                else if play.ranOutOfBounds == true { counts.counts[name,default:RaceCounts()].exits += 1 }
                else if play.tackle?.playerID == safety.id { counts.counts[name,default:RaceCounts()].creditedSafety += 1 }
                if before.yards >= goal && play.yards < goal {
                    counts.counts[name,default:RaceCounts()].scoresPrevented += 1
                    if counts.witnesses.count < 8 {
                        counts.witnesses.append("\(fixture.id)/\(play.id), \(match.quarterback.name), \(play.downAndSpot), \(play.yards) yd; safety \(safety.name); tackle \(play.tackle?.playerID ?? 0), slide \(current.scrambleSlide == true), exit \(play.ranOutOfBounds == true)")
                    }
                }
            }
            counts.counts[name,default:RaceCounts()].stillScored += play.yards >= goal ? 1 : 0
        }
    }
    output[calendar] = counts
}
let encoder = JSONEncoder()
encoder.outputFormatting = [.prettyPrinted,.sortedKeys]
try encoder.encode(output).write(to:URL(fileURLWithPath:CommandLine.arguments[1]))
