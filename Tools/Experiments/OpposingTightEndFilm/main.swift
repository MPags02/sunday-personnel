import Foundation
@testable import PersonnelCore

struct Packages: Codable {
    var snaps = 0, nickel = 0, dime = 0, dropbacks = 0
    var targetsToEnds = 0, catchesByEnds = 0, receivingYardsByEnds = 0
    var firstReadsCoveredByThirdLinebacker = 0, firstReadsCoveredBySlotBack = 0
    mutating func add(_ play: PlayEvent, ends: Set<Int>, people: [Int:Athlete]) {
        snaps += 1
        if play.personnel?.dimeBack != nil { dime += 1 }
        else if play.personnel?.nickel == true { nickel += 1 }
        if play.pass != nil { dropbacks += 1 }
        if let receiver = play.targetID, ends.contains(receiver) {
            targetsToEnds += 1
            if play.kind == .completion { catchesByEnds += 1; receivingYardsByEnds += play.yards }
        }
        if let receiver = play.firstReadID, ends.contains(receiver), play.coverID == play.defensiveUnit[6] {
            if people[play.defensiveUnit[6]]?.position == .lb { firstReadsCoveredByThirdLinebacker += 1 }
            else if people[play.defensiveUnit[6]]?.position == .cb { firstReadsCoveredBySlotBack += 1 }
        }
    }
}
struct ChangedSnap: Codable {
    let week: Int, offense: String, defense: String, quarter: Int, down: Int, distance: Int
    let ends: [String], estimatedTargetRates: [Double]
    let original: String, afterScouting: String, removed: [String], entered: [String]
    let play: String, firstRead: String?, coverage: String?
}
struct Season: Codable {
    var pairedGames = 0, weeksWithFilm = 0, regularSeasonGamesCompleted = 0
    var groups = [String: Packages](), shifts = [String: Int](), witnesses = [String: ChangedSnap]()
    var observedUsageOnOrdinaryCareer = [String: Int]()
}

let seed = UInt64(CommandLine.arguments[1])!
let folder = URL(fileURLWithPath: CommandLine.arguments[2])
let disk = CareerDisk(directory: folder)
var career = Career(seed: seed)
try career.acceptJob(career.openings[0])
var audit = Season()
func package(_ play: PlayEvent) -> String {
    if play.personnel?.dimeBack != nil { return "dime" }
    return play.personnel?.nickel == true ? "nickel" : "base"
}
while career.week <= 18 {
    let week = career.week
    var observedWeek = false
    var priorUse = [Int: [Int: TightEndReceivingUse]]()
    for (club, history) in career.tightEndFilmByClub ?? [:] {
        for game in history where game.year == career.year && (1...8).contains(week - game.week) {
            for (id, work) in game.players {
                priorUse[club,default:[:]][id,default:TightEndReceivingUse()].targets += work.targets
                priorUse[club,default:[:]][id,default:TightEndReceivingUse()].dropbacks += work.dropbacks
            }
        }
    }
    for fixture in career.schedule where fixture.week == week {
        let home = career.weeklyPlan(for: fixture.home, against: fixture.away).team
        let away = career.weeklyPlan(for: fixture.away, against: fixture.home).team
        let players = Dictionary(uniqueKeysWithValues:(home.players + away.players).map { ($0.id,$0) })
        var baseHome = home, baseAway = away
        baseHome.plan.opponentTightEndTargetRates = nil
        baseAway.plan.opponentTightEndTargetRates = nil
        let gameSeed = seed * 51_913 + UInt64(fixture.id)
        var first = try FootballGame(home: baseHome, away: baseAway, seed: gameSeed)
        var next = try FootballGame(home: home, away: away, seed: gameSeed)
        let before = first.finish(), after = next.finish()
        audit.pairedGames += 1
        func pair(_ play: PlayEvent) -> ([Int], [Double])? {
            guard play.personnel?.twoTightEnds == true, play.offensiveUnit.count == 11, play.defensiveUnit.count == 11,
                  play.spike != true, [.run,.incompletion,.completion,.scramble,.interception,.sack,.fumble].contains(play.kind) else { return nil }
            let ends = play.offensiveUnit.suffix(4).filter { players[$0]?.position == .te }
            guard ends.count == 2 else { return nil }
            let defense = play.offenseID == home.id ? away : home
            let rates = ends.compactMap { defense.plan.opponentTightEndTargetRates?[$0] }
            return (ends,rates)
        }
        for (arm,book) in [("usual",before),("scouted",after)] {
            for play in book.events {
                guard let (ends,rates) = pair(play) else { continue }
                if arm == "usual" && play.quarter <= 4 {
                    let offense = play.offenseID == home.id ? home : away
                    let positions = play.offensiveUnit.compactMap { players[$0]?.position }
                    let eligible = positions.filter { $0 == .rb }.count == 1 && positions.filter { $0 == .wr }.count == 2
                        && positions.filter { $0 == .te }.count == 2
                    if eligible {
                        audit.observedUsageOnOrdinaryCareer["twoTE",default:0] += 1
                        let use = ends.compactMap { priorUse[offense.id]?[$0] }
                        if use.count == 2 && use.allSatisfy({ $0.dropbacks >= 40 }) {
                            audit.observedUsageOnOrdinaryCareer["bothWithFortyPriorDropbacks",default:0] += 1
                            let rate = use.map { Double($0.targets) / Double($0.dropbacks) }.min()!
                            let role = rate >= 0.15 ? "bothFrequentlyTargeted" : rate <= 0.08 ? "oneRarelyTargeted" : "middle"
                            audit.observedUsageOnOrdinaryCareer[role,default:0] += 1
                        }
                    }
                }
                let role: String
                if rates.count < 2 { role = "unknown" }
                else if rates.min()! >= 0.15 { role = "bothFrequentlyTargeted" }
                else if rates.min()! <= 0.08 { role = "oneRarelyTargeted" }
                else { role = "middle" }
                if rates.count == 2 { observedWeek = true }
                audit.groups[arm+"-"+role,default:Packages()].add(play, ends:Set(ends), people:players)
            }
        }
        // Only compare a substitution directly while the entire preceding game history is identical.
        for (old, new) in zip(before.events,after.events) {
            if old == new { continue }
            if old.offensiveUnit == new.offensiveUnit, old.offenseID == new.offenseID, old.down == new.down,
               old.toGo == new.toGo, old.spot == new.spot, old.quarter == new.quarter, old.seconds == new.seconds,
               package(old) != package(new), let (ends,rates) = pair(new), rates.count == 2 {
                let mode = package(old)+"-to-"+package(new)
                audit.shifts[mode,default:0] += 1
                if audit.witnesses[mode] == nil {
                    let offense = new.offenseID == home.id ? home : away
                    let defense = new.offenseID == home.id ? away : home
                    let removed = old.defensiveUnit.filter { !new.defensiveUnit.contains($0) }.map { players[$0]!.name }
                    let entered = new.defensiveUnit.filter { !old.defensiveUnit.contains($0) }.map { players[$0]!.name }
                    audit.witnesses[mode] = ChangedSnap(week:week, offense:offense.name, defense:defense.name,
                        quarter:new.quarter, down:new.down, distance:new.toGo, ends:ends.map{players[$0]!.name},
                        estimatedTargetRates:rates, original:package(old), afterScouting:package(new),
                        removed:removed, entered:entered, play:new.kind.rawValue,
                        firstRead:new.firstReadID.flatMap{players[$0]?.name}, coverage:new.coverID.flatMap{players[$0]?.name})
                }
            }
            break
        }
    }
    if observedWeek { audit.weeksWithFilm += 1 }
    try career.advanceWeek()
    if week == 8 || week == 18 {
        try disk.save(career)
        let reopened = try disk.load(career.id)
        precondition(reopened.tightEndFilmByClub == career.tightEndFilmByClub)
        career = reopened
    }
}
audit.regularSeasonGamesCompleted = career.schedule.filter { $0.week <= 18 && $0.played }.count
precondition(audit.pairedGames == 272 && audit.regularSeasonGamesCompleted == 272 && audit.weeksWithFilm > 0)
let encoder = JSONEncoder()
encoder.outputFormatting = [.prettyPrinted,.sortedKeys]
try encoder.encode(audit).write(to: URL(fileURLWithPath: CommandLine.arguments[3]))
