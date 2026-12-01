import Foundation
@testable import PersonnelCore

struct Counts: Encodable {
    var games = 0, points = 0, dropbacks = 0, clean = 0, pressured = 0
    var sacks = 0, sackYards = 0, passes = 0, passingYards = 0, touchdowns = 0, interceptions = 0, discards = 0
    var pressuredRuns = 0, cleanRuns = 0, cleanYards = 0, pressuredYards = 0, knownThrows = 0
    var cleanConversions = 0, slides = 0, cleanScores = 0, twoHigh = 0, designedKeeps = 0
    var fastClean = 0, slowClean = 0, brokenChecks = 0, matchedControls = 0
    var earlierDecision: [String:Int] = [:], byDown: [Int:Int] = [:], time: [String:Int] = [:]
    var namedPlays: [String] = [], sameLook: [String:Int] = [:]
    var byPasser: [Int:Int] = [:], scrambleYardsByPasser: [Int:Int] = [:]
    var clocks: [Double] = [], takeoffDepth: [Double] = []
    var formerConversions = 0, formerScores = 0, fourthDownConversions = 0
    var fourthDownWitnesses: [String] = []
}

func isVoluntary(_ pass: PassEvidence) -> Bool {
    pass.result == .scrambled && !pass.pressured
}

func timeBin(_ seconds: Double) -> String {
    if seconds < 2.5 { return "under 2.5" }
    if seconds < 3.5 { return "2.5 to <3.5" }
    return "3.5+"
}

var totals: [Int:Counts] = [:]
let seeds = CommandLine.arguments.dropFirst(2).compactMap(Int.init)
for calendar in seeds {
    let league = Career(seed: UInt64(calendar))
    var counts = Counts()
    for fixture in league.schedule {
        var game = try FootballGame(home: league.clubs[fixture.home], away: league.clubs[fixture.away],
                                    seed: UInt64(calendar * 1000 + fixture.id))
        var calls: [Int:(PassMatchup,UInt64)] = [:]
        game.observePass = { _, id, look, seed in calls[id] = (look,seed) }
        let book = game.finish()
        counts.games += 1
        counts.points += book.homePoints + book.awayPoints
        for event in book.events {
            if event.readOption?.kept == true { counts.designedKeeps += 1 }
            guard let pass = event.pass, let (look,seed) = calls[event.id] else { continue }
            counts.dropbacks += 1
            if pass.pressured { counts.pressured += 1 } else { counts.clean += 1 }
            switch pass.result {
            case .sacked: counts.sacks += 1; counts.sackYards += -event.yards
            case .scrambled:
                let id = look.quarterback.id
                counts.byPasser[id, default:0] += 1
                counts.scrambleYardsByPasser[id,default:0] += event.yards
                if pass.pressured { counts.pressuredRuns += 1; counts.pressuredYards += event.yards }
            case .caught: counts.passes += 1; counts.passingYards += event.yards; counts.touchdowns += event.points >= 6 ? 1 : 0
            case .thrownAway: counts.discards += 1; counts.passes += 1
            case .intercepted: counts.interceptions += 1; counts.passes += 1
            case .incomplete: counts.passes += 1
            }
            if !pass.pressured, !pass.separated, pass.secondRead?.open == false, look.screen == nil,
               (!look.finalPassingChance || event.down == 4), let duties = look.duties,
               look.holdsOutlet == true || !duties.outletRead(receiver: look.outlet, shell: look.shell, learning: look.coverageLearning, seed: seed).chart.open {
                counts.knownThrows += 1
                // Alter one piece of this same QB and leave the lineup, call, assignments and random draw fixed.
                for label in ["speed 60", "speed 90", "risk 0.1", "risk 0.9", "patience 0.1", "patience 0.9", "long third", "short fourth", "long fourth", "must preserve clock"] {
                    var alternate = look
                    switch label {
                    case "speed 60": alternate.quarterback.skills.speed = 60
                    case "speed 90": alternate.quarterback.skills.speed = 90
                    case "risk 0.1": alternate.quarterback.style.risk = 0.1
                    case "risk 0.9": alternate.quarterback.style.risk = 0.9
                    case "patience 0.1": alternate.quarterback.style.patience = 0.1
                    case "patience 0.9": alternate.quarterback.style.patience = 0.9
                    case "long third": alternate.scrambleSituation = ScrambleSituation(down: 3, distance: 20, mustKeepGoing: false)
                    case "short fourth","long fourth":
                        guard look.yardsToGoal >= 18 else { continue }
                        alternate.finalPassingChance = true
                        alternate.scrambleSituation = ScrambleSituation(down: 4, distance: label == "short fourth" ? 2 : 18, mustKeepGoing: false)
                    default: alternate.scrambleSituation = ScrambleSituation(down: 2, distance: 10, mustKeepGoing: true)
                    }
                    if isVoluntary(Passing.resolve(alternate,seed:seed)) { counts.sameLook[label,default:0] += 1 }
                }
            }
            guard isVoluntary(pass) else { continue }
            counts.cleanRuns += 1
            counts.cleanYards += event.yards
            counts.cleanConversions += event.firstDown || event.points >= 6 ? 1 : 0
            counts.cleanScores += event.points >= 6 ? 1 : 0
            counts.fourthDownConversions += event.down == 4 && (event.firstDown || event.points >= 6) ? 1 : 0
            if event.down == 4 {
                counts.fourthDownWitnesses.append("\(fixture.id)/\(event.id) \(look.quarterback.name), \(event.downAndSpot), \(event.yards) yd")
            }
            counts.slides += pass.scrambleSlide == true ? 1 : 0
            counts.clocks.append((pass.actionTime * 100).rounded() / 100)
            // The same observer compiles against older public engines without this chart.
            if let chart = try JSONSerialization.jsonObject(with: JSONEncoder().encode(pass)) as? [String:Any],
               let depth = chart["cleanPocketRunDepth"] as? Double {
                counts.takeoffDepth.append((depth * 100).rounded() / 100)
            }
            counts.byDown[event.down,default:0] += 1
            counts.time[timeBin(pass.actionTime),default:0] += 1
            counts.twoHigh += look.shell == .quarters ? 1 : 0
            counts.fastClean += look.quarterback.skills.speed >= 80 ? 1 : 0
            counts.slowClean += look.quarterback.skills.speed < 65 ? 1 : 0
            if pass.separated || pass.secondRead?.open != false || pass.actionTime >= pass.pressureTime ||
                event.readOption != nil || event.defenderID != nil || event.targetID != nil || event.carrierID != event.passerID {
                counts.brokenChecks += 1
            }
            var former = look
            former.scrambleSituation = ScrambleSituation(down: event.down, distance: event.toGo, mustKeepGoing: true)
            let threw = Passing.resolve(former, seed: seed)
            counts.earlierDecision[threw.result.rawValue,default:0] += 1
            counts.formerConversions += threw.result == .caught && threw.yards >= event.toGo ? 1 : 0
            counts.formerScores += threw.result == .caught && threw.yards >= look.yardsToGoal ? 1 : 0
            if !threw.pressured && threw.result != .scrambled { counts.matchedControls += 1 }
            if counts.namedPlays.count < 15 {
                counts.namedPlays.append("\(fixture.id)/\(event.id) \(look.quarterback.name), \(event.downAndSpot), \(pass.actionTime)s; \(event.yards) yd, previously \(threw.result.rawValue) for \(threw.yards)")
            }
        }
    }
    totals[calendar] = counts
}
let out = JSONEncoder()
out.outputFormatting = [.prettyPrinted,.sortedKeys]
try out.encode(totals).write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
