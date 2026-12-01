import Foundation
import PersonnelCore

func bucket(_ yards: Int) -> String {
    if yards < 0 { return "negative" }
    if yards == 0 { return "zero" }
    if yards < 7 { return "1-6" }
    if yards < 14 { return "7-13" }
    if yards < 20 { return "14-19" }
    if yards < 40 { return "20-39" }
    if yards < 71 { return "40-70" }
    return "71+"
}

struct Study: Encodable {
    let seed: UInt64
    var fixtures = 0, field = 0, goal = 0, endZone = 0
    var results = [String: [String: Int]]()
    var named = [String: String]()
    mutating func add(_ group: String, _ result: String) {
        results[group, default: [:]][result, default: 0] += 1
    }
}
var all = [Study]()
for arg in CommandLine.arguments.dropFirst() {
    let seed = UInt64(arg)!
    var league = Career(seed: seed), study = Study(seed: seed)
    try league.acceptJob(league.openings[0])
    for f in league.schedule where f.week <= 18 {
        let home = league.weeklyPlan(for: f.home, against: f.away).team, away = league.weeklyPlan(for: f.away, against: f.home).team
        let roster = Dictionary(uniqueKeysWithValues: (home.players + away.players).map { ($0.id, $0) })
        let gameSeed = seed * 5141 + UInt64(f.id)
        var game = try FootballGame(home: home, away: away, seed: gameSeed)
        study.fixtures += 1
        for p in game.finish().events where p.kind == .interception {
            guard let who = p.defenderID, let runner = roster[who], let air = p.pass?.targetAirYards else { fatalError("Uncharted pick") }
            let own = 100 - (p.spot + air)
            if own <= 0 { study.endZone += 1; continue }
            if own >= 100 { study.goal += 1; continue }
            study.field += 1
            let offense = p.offensiveUnit.compactMap { roster[$0] }
            var ticket = RandomSource(seed: gameSeed ^ UInt64(p.id) &* 0x274d83aa5f01036b)
            let geometry = ticket.next(), chase = ticket.next()
            let y = InterceptionPursuit.run(runner, offense: offense, event: p, own: own, catchSeed: geometry, chaseSeed: chase)
            let stop = y.chart.pursuerID
            let result = y.chart.finish == .touchdown ? "score" : bucket(y.yards)
            study.add("result", result)
            study.add("air " + (air < 0 ? "negative" : air < 10 ? "0-9" : air < 20 ? "10-19" : "20+"), result)
            if air < 0 { study.add("behind line / " + (p.pass?.screen?.rawValue ?? "ordinary pass"), result) }
            if air < 0 { study.add("behind line / " + runner.position.rawValue, result) }
            study.add(p.pass?.interceptionAttemptID != nil ? "charted ball attempt" : (p.pass?.catchPointDefenderID != nil ? "charted at ball" : "errant throw"), result)
            study.add("position " + runner.position.rawValue, result)
            study.add("finish", y.chart.finish.rawValue)
            if let stop {
                precondition(p.offensiveUnit.contains(stop))
                study.add("tackler", roster[stop]!.position.rawValue)
                study.add(stop == p.targetID ? "target stopped" : "other stopped", result)
            }
            if y.chart.finish == .touchdown { precondition(own + y.yards == 100) }
            else { precondition((1...99).contains(own + y.yards)) }
            var fast = runner, slow = runner
            fast.skills.speed = 92
            slow.skills.speed = 54
            let f = InterceptionPursuit.run(fast, offense: offense, event: p, own: own, catchSeed: geometry, chaseSeed: chase)
            let s = InterceptionPursuit.run(slow, offense: offense, event: p, own: own, catchSeed: geometry, chaseSeed: chase)
            study.add("fast", f.chart.finish == .touchdown ? "score" : bucket(f.yards))
            study.add("slow", s.chart.finish == .touchdown ? "score" : bucket(s.yards))
            let stopName = stop.flatMap { roster[$0]?.name } ?? y.chart.finish.rawValue
            if study.named[result] == nil {
                study.named[result] = "\(runner.name) from own \(own), \(y.yards) yards, \(stopName), play \(p.id) game \(gameSeed)"
            }
        }
    }
    all.append(study)
}
let enc = JSONEncoder()
enc.outputFormatting = [.prettyPrinted, .sortedKeys]
FileHandle.standardOutput.write(try enc.encode(all))
