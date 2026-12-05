import Foundation

var games = 0, dropbacks = 0, automaticFirstDowns = 0, flagsInFlight = 0
var yards: [Int] = [], awardedDepths: [Int] = [], positions: [String: Int] = [:]
for leagueSeed in [64_511, 70_001, 70_002, 70_003, 70_004, 70_005] {
    let clubs = Career(seed: UInt64(leagueSeed)).clubs
    for offset in 1...68 {
        let home = clubs[offset % 32], away = clubs[(offset + 11) % 32]
        let roster = Dictionary(uniqueKeysWithValues: (home.players + away.players).map { ($0.id, $0.position.rawValue) })
        var sim = try FootballGame(home: home, away: away, seed: UInt64(leagueSeed + offset))
        let book = sim.finish()
        games += 1
        for event in book.events {
            if event.pass != nil { dropbacks += 1 }
            guard event.kind == .defensivePenalty && event.detail.hasPrefix("Pass interference") else { continue }
            dropbacks += 1
            yards.append(event.yards)
            precondition(event.firstDown, "Accepted interference must award a first down.")
            automaticFirstDowns += 1
            #if DPI_FLIGHT_CANDIDATE
            guard let call = event.defensivePassInterference else {
                fatalError("Accepted interference is missing its catch-point chart.")
            }
            precondition(event.yards == call.enforcedYards(from: event.spot))
            precondition(event.defensiveUnit.contains(call.defenderID))
            awardedDepths.append(call.airYards)
            if call.restrictedDuringFlight == true { flagsInFlight += 1 }
            positions[roster[call.defenderID] ?? "unknown", default: 0] += 1
            #endif
        }
    }
}
let ordered = yards.sorted()
let median = ordered.isEmpty ? 0 : ordered[ordered.count / 2]
let p90 = ordered.isEmpty ? 0 : ordered[Int(Double(ordered.count - 1) * 0.90)]
print("Games: \(games); dropbacks: \(dropbacks); DPI: \(yards.count); first downs: \(automaticFirstDowns)")
print("DPI/team-game: \(Double(yards.count) / Double(2 * games)); DPI/100 dropbacks: \(100 * Double(yards.count) / Double(dropbacks))")
print("Award mean: \(Double(yards.reduce(0,+)) / Double(max(1,yards.count))); median: \(median); p90: \(p90); 20+ yards: \(yards.filter { $0 >= 20 }.count)")
#if DPI_FLIGHT_CANDIDATE
print("Restricted during flight: \(flagsInFlight); charted throws >=20 yards: \(awardedDepths.filter { $0 >= 20 }.count)")
for role in positions.keys.sorted() { print("Defender \(role): \(positions[role, default: 0])") }
#endif

enum InterferenceTrace {
    private static var totals: [String: [String: Int]] = [:]

    static func count(_ label: String, depth: Int) {
        let band = depth < 10 ? "00-09" : (depth < 20 ? "10-19" : "20+")
        totals[band, default: [:]][label, default: 0] += 1
    }

    static func report() {
        for band in totals.keys.sorted() {
            let counts = totals[band, default: [:]]
            for category in counts.keys.sorted() {
                print("Interference input \(band) \(category): \(counts[category, default: 0])")
            }
        }
    }
}

InterferenceTrace.report()
