import Foundation
import PersonnelCore

// The optional diagnostic fields exist only on the instrumented copy of the original engine.
struct Trace: Decodable { let traceHoldingKind: PlayKind?; let traceHoldingGain, declinedHoldingOn: Int? }
struct Flag: Codable {
    let fixture, week, home, away, play, quarter, seconds, down, spot, needed: Int
    let offense: Int
    let kind: String, originalKind: String?, originalYards: Int?
    let decision, namedBlocker, listedPosition: String
    let nextClub, nextSpot, nextDown: Int?
    let homeScore, awayScore: Int
    let nextResult: String?
}
struct Calendar: Codable {
    let seed: UInt64
    var games = 0, points = 0, offensivePenalties = 0, liveAcceptedHolds = 0
    var results = [String:Int](), fourth = [Flag]()
}
var calendars = [Calendar]()
let encoder = JSONEncoder(), decoder = JSONDecoder()
for arg in CommandLine.arguments.dropFirst() {
    let seed = UInt64(arg)!
    var league = Career(seed: seed), report = Calendar(seed: seed)
    try league.acceptJob(league.openings[0])
    for f in league.schedule where f.week <= 18 {
        let home = league.weeklyPlan(for: f.home, against: f.away).team
        let away = league.weeklyPlan(for: f.away, against: f.home).team
        let people = Dictionary(uniqueKeysWithValues: (home.players + away.players).map { ($0.id, $0) })
        var sim = try FootballGame(home: home, away: away, seed: seed * 5141 + UInt64(f.id))
        let book = sim.finish()
        report.games += 1
        report.points += book.homePoints + book.awayPoints
        for (index, p) in book.events.enumerated() {
            if p.kind == .offensivePenalty { report.offensivePenalties += 1 }
            guard p.detail.localizedCaseInsensitiveContains("holding on") else { continue }
            let trace = try decoder.decode(Trace.self, from: encoder.encode(p))
            let accepted = p.kind == .offensivePenalty
            if accepted { report.liveAcceptedHolds += 1 }
            guard p.down == 4 else { continue }
            let k = accepted ? trace.traceHoldingKind : p.kind
            let yards = accepted ? trace.traceHoldingGain : p.yards
            let result = yards.map { $0 < p.toGo ? "stopped" : "converted" } ?? "unobserved"
            let decision = accepted ? "accepted" : "declined"
            report.results[result + " / " + decision, default: 0] += 1
            let next = index + 1 < book.events.count ? book.events[index + 1] : nil
            if !accepted {
                guard let id = trace.declinedHoldingOn else { preconditionFailure("No flagged blocker") }
                precondition(p.offensiveUnit.contains(id) && p.yards < p.toGo)
                if let next, next.quarter == p.quarter, p.points == 0 {
                    precondition(next.offenseID != p.offenseID && next.down == 1 && next.spot == 100 - p.spot - p.yards)
                }
            }
            let named = trace.declinedHoldingOn.flatMap { people[$0] } ?? p.offensiveUnit.compactMap { people[$0] }
                .first { p.detail.hasPrefix("Holding on \($0.name) during the block.") }
            let witness = Flag(fixture: f.id, week: f.week, home: f.home, away: f.away, play: p.id,
                quarter: p.quarter, seconds: p.seconds, down: p.down, spot: p.spot, needed: p.toGo, offense: p.offenseID,
                kind: p.kind.rawValue, originalKind: k?.rawValue, originalYards: yards, decision: decision,
                namedBlocker: named?.name ?? p.detail, listedPosition: named?.position.rawValue ?? "unknown",
                nextClub: next?.offenseID, nextSpot: next?.spot, nextDown: next?.down, homeScore: book.homePoints,
                awayScore: book.awayPoints, nextResult: next?.kind.rawValue)
            report.fourth.append(witness)
        }
    }
    calendars.append(report)
}
encoder.outputFormatting = [.prettyPrinted,.sortedKeys]
FileHandle.standardOutput.write(try encoder.encode(calendars))
