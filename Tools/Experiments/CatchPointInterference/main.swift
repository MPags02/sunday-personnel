import Foundation

let rosterSeeds: [UInt64] = [64_511, 70_001, 70_002, 70_003, 70_004, 70_005]
let schedule = CalendarMaker.regularSeason(year: 2026, finish: Array(0..<32))
precondition(schedule.count == 272)
var yards: [Int] = []
var firstDowns = 0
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

CatchPointAudit.report()

enum CatchPointAudit {
    struct Counts {
        var throwsSeen = 0
        var reachable = 0
        var chartedArrival = 0
        var close = 0
        var closeTrailing = 0
        var closeTracked = 0
        var firstBall = 0
        var receiverContact = 0
        var closeAtReleaseOnly = 0
        var offeredToWhistle = 0
    }
    static var buckets = Array(repeating: Counts(), count: 4)

    static func file(air: Int, reachable: Bool, arrival: FieldCatchPoint.Arrival?,
                     receiverContact: Bool, ballFirst: Bool, onRelease: Double?) {
        let bucket = air < 10 ? 0 : (air < 20 ? 1 : (air < 30 ? 2 : 3))
        buckets[bucket].throwsSeen += 1
        guard reachable else { return }
        buckets[bucket].reachable += 1
        if arrival != nil { buckets[bucket].chartedArrival += 1 }
        let close = (arrival?.distance ?? .infinity) < 1.05
        if close { buckets[bucket].close += 1 }
        if close && (arrival?.position.forward ?? 0) < 0 { buckets[bucket].closeTrailing += 1 }
        if close && arrival?.markerTrackedBall == true { buckets[bucket].closeTracked += 1 }
        if ballFirst { buckets[bucket].firstBall += 1 }
        if receiverContact { buckets[bucket].receiverContact += 1 }
        if !close && (onRelease ?? .infinity) < 1.05 { buckets[bucket].closeAtReleaseOnly += 1 }
        if !ballFirst && (close || receiverContact) { buckets[bucket].offeredToWhistle += 1 }
    }

    static func report() {
        for (label, row) in zip(["2–9", "10–19", "20–29", "30+"], buckets) {
            print("DPI opportunities \(label): throws \(row.throwsSeen), reachable \(row.reachable), charted arrival \(row.chartedArrival), close \(row.close), trailing close \(row.closeTrailing), tracked close \(row.closeTracked), legal ball first \(row.firstBall), explicit receiver contact \(row.receiverContact), close only at release \(row.closeAtReleaseOnly), reached whistle \(row.offeredToWhistle)")
        }
    }
}
