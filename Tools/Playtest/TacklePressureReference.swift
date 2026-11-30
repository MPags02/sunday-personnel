import Foundation

@testable import PersonnelCore

struct Fixture: Decodable {
    let seed: UInt64
    let home, away: GameClub
}

struct Rates: Codable {
    var sets = 0
    var observed = 0
    var expectedHundredths = 0

    mutating func record(_ reference: PressureReference) {
        sets += reference.sets
        observed += reference.pressures
        expectedHundredths += Int((100 * reference.expected).rounded())
    }
}

struct Study: Codable {
    var games = 0
    var rates = [String: Rates]()
}

let folder = URL(fileURLWithPath: CommandLine.arguments[1])
let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
    .filter { $0.lastPathComponent.contains("-match-") && $0.pathExtension == "json" }
    .sorted { $0.lastPathComponent < $1.lastPathComponent }
var study = Study()
for url in files {
    let fixture = try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url))
    let players = Dictionary(uniqueKeysWithValues: (fixture.home.players + fixture.away.players).map { ($0.id, $0) })
    var game = try FootballGame(home: fixture.home, away: fixture.away, seed: fixture.seed)
    let book = game.finish()
    study.games += 1
    for play in book.events {
        guard let pass = play.pass else { continue }
        var snap = GameRecord(homeID: book.homeID, awayID: book.awayID)
        snap.chartsSackProtection = book.chartsSackProtection
        snap.chartsMultiplePressures = book.chartsMultiplePressures
        snap.append(play)
        for (id, line) in snap.players {
            guard players[id]?.position == .ot, let ref = line.film?.blockingReference else { continue }
            let call = pass.screen == nil ? "other" : "screen"
            let depth = pass.lookedDeep ? "deep" : "underneath"
            let pressure = pass.blitz == nil ? "four" : "five"
            let coverage = play.coverage == .press ? "man" : "zone"
            let assigned = pass.pickup?.opponentID
            let helpLane = pass.pickup?.lane ?? .edge
            let help = play.extraBlocker == true && pass.blitz?.helperPicksUp != true
                ? (helpLane == .edge ? "edge help" : "inside help") : "no extra help"
            let time = pass.decisionTime < 2 ? "<2" : pass.decisionTime < 2.5 ? "2–2.5"
                : pass.decisionTime < 3 ? "2.5–3" : "3+"
            var groups = ["all","type \(call)", "call \(call) \(depth)",
                          "front \(call) \(pressure)", "help \(call) \(help)",
                          "release \(call) \(time)", "coverage \(call) \(coverage)",
                          "bucket \(call) \(depth) \(coverage) \(help)"]
            if assigned != nil, help == "edge help" {
                groups.append("chip \(call) \(pass.pickup?.madeContact == true ? "contact" : "missed")")
            }
            for category in groups { study.rates[category, default: Rates()].record(ref) }
        }
    }
}
let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys]
print(String(decoding: try encoder.encode(study), as: UTF8.self))
