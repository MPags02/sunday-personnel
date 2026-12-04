import Foundation

let rosterSeeds: [UInt64] = [64_511, 70_001, 70_002, 70_003, 70_004, 70_005]
let schedule = CalendarMaker.regularSeason(year: 2026, finish: Array(0..<32))
precondition(schedule.count == 272)
var yards: [Int] = []
var firstDowns = 0
#if CHARTED_DPI
var flagsOnDeepTargets = 0
#endif
var games = 0

for (rotation, seed) in rosterSeeds.enumerated() {
    let clubs = Career(seed: seed).clubs
    for sampled in stride(from: rotation % 4, to: schedule.count, by: 4) {
        let fixture = schedule[sampled]
        let gameSeed = seed * 1_000_003 + UInt64(sampled)
        var game = try FootballGame(home: clubs[fixture.home], away: clubs[fixture.away], seed: gameSeed)
        for event in game.finish().events where event.kind == .defensivePenalty
            && event.detail.hasPrefix("Pass interference on ") {
            yards.append(event.yards)
            #if CHARTED_DPI
            guard let call = event.defensivePassInterference else { fatalError("New DPI is missing its chart") }
            if call.airYards >= 20 { flagsOnDeepTargets += 1 }
            precondition(call.enforcedYards(from: event.spot) == event.yards)
            #endif
            if event.firstDown { firstDowns += 1 }
        }
        games += 1
    }
}

precondition(games == 408)
precondition(firstDowns == yards.count)
let sorted = yards.sorted()
let total = sorted.reduce(0, +)
func quantile(_ rank: Double) -> Int {
    guard !sorted.isEmpty else { return 0 }
    return sorted[Int(Double(sorted.count - 1) * rank)]
}
let mean = sorted.isEmpty ? 0 : Double(total) / Double(sorted.count)
let rate = Double(sorted.count) / Double(games * 2)
print("Games: \(games) (\(games * 2) team-games)")
print("Accepted DPI: \(yards.count)")
print("DPI per team-game: \(String(format: "%.4f", rate))")
print("Awarded yards: \(total), mean \(String(format: "%.2f", mean)), median \(quantile(0.5)), p90 \(quantile(0.9))")
print("Automatic first downs: \(firstDowns)")

let longAwards = sorted.lazy.filter { $0 >= 20 }.count
print("Accepted DPI awarding at least 20 yards: \(longAwards)")
#if CHARTED_DPI
print("Accepted DPI on throws of 20+ air yards: \(flagsOnDeepTargets)")
#endif
