import Foundation
@testable import PersonnelCore

struct Rushing: Encodable {
    var runs = 0, yards = 0, touchdowns = 0, firstDowns = 0, slides = 0
    mutating func add(_ gain: Int, goal: Int, needed: Int, slid: Bool) {
        runs += 1
        yards += gain
        touchdowns += gain >= goal ? 1 : 0
        firstDowns += gain >= needed ? 1 : 0
        slides += slid ? 1 : 0
    }
}
struct Season: Encodable {
    var games = 0, points = 0, dropbacks = 0, sacks = 0, sackYards = 0, pressures = 0
    var rushing = [String:Rushing]()
    var originalOnSameCall = [String:Rushing]()
    var sameDecisions = 0, newUnderneathStops = 0, newSafetyStops = 0, preventedTD = 0
    var unchangedBeyondGoalArea = 0, changedBeyondGoalArea = 0, protectedStops = 0
    var newSlides = 0, sidelineExits = 0, unknownStops = 0
    var counterexamples = [String]()
}
func fieldArea(_ goal: Int) -> String {
    if goal <= 5 { return "1-5" }
    if goal <= 10 { return "6-10" }
    if goal <= 17 { return "11-17" }
    if goal <= 20 { return "18-20" }
    return "21+"
}

var report = [Int:Season]()
for argument in CommandLine.arguments.dropFirst(2) {
    let calendar = Int(argument)!
    let league = Career(seed: UInt64(calendar))
    var season = Season()
    for fixture in league.schedule {
        var game = try FootballGame(home: league.clubs[fixture.home], away: league.clubs[fixture.away],
                                    seed: UInt64(calendar*1000+fixture.id))
        var calls = [Int:(PassMatchup,UInt64)]()
        game.observePass = { _,id,matchup,seed in calls[id] = (matchup,seed) }
        let book = game.finish()
        season.games += 1
        season.points += book.homePoints + book.awayPoints
        for play in book.events {
            guard let pass = play.pass, let (look,seed) = calls[play.id] else { continue }
            season.dropbacks += 1
            season.pressures += pass.pressured ? 1 : 0
            if pass.result == .sacked {
                season.sacks += 1
                season.sackYards -= play.yards
            }
            guard pass.result == .scrambled else { continue }
            let goal = look.yardsToGoal
            let key = (pass.pressured ? "pressure " : "clean ") + fieldArea(goal)
            season.rushing[key,default:Rushing()].add(play.yards, goal:goal, needed:play.toGo, slid:pass.scrambleSlide == true)
            #if GOAL_LINE_PURSUIT
            var original = look
            original.scrambleSide = nil
            #else
            let original = look
            #endif
            let before = Passing.resolve(original,seed:seed)
            season.originalOnSameCall[key,default:Rushing()].add(before.yards, goal:goal, needed:play.toGo, slid:before.scrambleSlide == true)
            precondition(before.result == pass.result && before.pressured == pass.pressured &&
                         before.scrambleLane == pass.scrambleLane && before.actionTime == pass.actionTime)
            season.sameDecisions += 1
            if goal >= 18 {
                if before == Passing.resolve(look,seed:seed) { season.unchangedBeyondGoalArea += 1 } else { season.changedBeyondGoalArea += 1 }
            }
            if before.yards >= goal && play.yards < goal {
                season.preventedTD += 1
                if pass.scrambleSlide == true { season.newSlides += 1 }
                else if play.ranOutOfBounds == true { season.sidelineExits += 1 }
                else if pass.scrambleTacklerID != nil && play.tackle?.playerID == pass.scrambleTacklerID { season.newSafetyStops += 1 }
                else if play.tackle != nil { season.newUnderneathStops += 1 }
                else { season.unknownStops += 1 }
                if look.holdsOutlet == true { season.protectedStops += 1 }
                if season.counterexamples.count < 10 {
                    season.counterexamples.append("\(fixture.id)/\(play.id) \(look.quarterback.name), \(play.downAndSpot), \(play.yards) yd, tackler \(play.tackle?.playerID ?? 0).")
                }
            }
        }
    }
    report[calendar] = season
}
let data = JSONEncoder()
data.outputFormatting = [.sortedKeys,.prettyPrinted]
try data.encode(report).write(to:URL(fileURLWithPath:CommandLine.arguments[1]))
