import Foundation
import PersonnelCore

// Read the new chart by its wire format so this same executable source compiles on both cores.
struct OptionalChart: Decodable {
    struct Call: Decodable {
        struct Block: Decodable { let blockerID, defenderID: Int; let duty: String }
        let block: Block?
    }
    let offensiveHolding: Call?
}

struct Fixture: Codable {
    let fixtureID, homePoints, awayPoints, plays: Int
    let resultsDigest, boxDigest: String
}

struct Flag: Codable {
    let fixtureID, play, down, spot, needed, quarter, seconds, offense: Int
    let accepted: Bool
    let position, name, duty: String?
    let defender: String?
}

struct Calendar: Codable {
    let seed: UInt64
    var games = [Fixture](), calls = [Flag]()
}

struct Digest {
    private var value = UInt64(0xcbf29ce484222325)
    mutating func add(_ byte: UInt8) { value = (value ^ UInt64(byte)) &* 0x100000001b3 }
    mutating func number(_ integer: Int) {
        var bits = Int64(integer).littleEndian
        withUnsafeBytes(of: &bits) { bytes in
            for byte in bytes { add(byte) }
        }
    }
    var hex: String { String(value, radix: 16) }
}

// Swift Codable records these two enum-keyed dictionaries as alternating keys and values.
// Their order can differ between processes even when the entire individual box is identical.
func canonicalBox(_ object: Any, field: String = "") -> Any {
    if let map = object as? [String: Any] {
        var sorted = [String: Any]()
        for (key, value) in map { sorted[key] = canonicalBox(value, field: key) }
        return sorted
    }
    if let array = object as? [Any] {
        if field == "runs" || field == "locations" {
            precondition(array.count.isMultiple(of: 2))
            var keyed = [String: Any]()
            for index in stride(from: 0, to: array.count, by: 2) {
                let key = array[index] as! String
                precondition(keyed[key] == nil)
                keyed[key] = canonicalBox(array[index + 1])
            }
            return keyed
        }
        return array.map { canonicalBox($0) }
    }
    return object
}

let encoder = JSONEncoder(), decoder = JSONDecoder()
encoder.outputFormatting = .sortedKeys
let kinds: [PlayKind] = [.run, .completion, .incompletion, .interception, .sack, .scramble, .fumble, .kneel,
                         .kickoff, .punt, .fieldGoal, .missedKick, .offensivePenalty, .defensivePenalty]
var output = [Calendar]()
for arg in CommandLine.arguments.dropFirst() {
    let seed = UInt64(arg)!
    var league = Career(seed: seed), calendar = Calendar(seed: seed)
    try league.acceptJob(league.openings[0])
    for fixture in league.schedule where fixture.week <= 18 {
        if ProcessInfo.processInfo.environment["HOLDING_BOX_DUMP"] != nil && fixture.id != 0 { continue }
        let home = league.weeklyPlan(for: fixture.home, against: fixture.away).team
        let away = league.weeklyPlan(for: fixture.away, against: fixture.home).team
        let people = Dictionary(uniqueKeysWithValues: (home.players + away.players).map { ($0.id, $0) })
        var game = try FootballGame(home: home, away: away, seed: seed * 5141 + UInt64(fixture.id))
        let book = game.finish()
        if let folder = ProcessInfo.processInfo.environment["HOLDING_BOX_DUMP"],
           fixture.id == 0 {
            let url = URL(fileURLWithPath: folder).appendingPathComponent("box-\(seed)-\(fixture.id).json")
            try encoder.encode(book.players).write(to: url)
        }
        var plays = Digest(), box = Digest()
        for p in book.events {
            for value in [p.id, p.quarter, p.seconds, p.spot, p.offenseID, p.down, p.toGo,
                          kinds.firstIndex(of: p.kind)!, p.yards, p.points, p.scoringTeam ?? -1,
                          p.carrierID ?? -1, p.passerID ?? -1, p.targetID ?? -1, p.rusherID ?? -1,
                          p.defenderID ?? -1, p.injuredID ?? -1, p.recoveryWeeks ?? -1] { plays.number(value) }
            guard p.detail.lowercased().contains("holding") else { continue }
            guard p.kind == .offensivePenalty || p.detail.contains("declined.") else { continue }
            let chart = try decoder.decode(OptionalChart.self, from: encoder.encode(p)).offensiveHolding?.block
            let named = chart.flatMap { people[$0.blockerID] } ?? p.declinedHoldingOn.flatMap { people[$0] }
                ?? p.offensiveUnit.compactMap { people[$0] }.first { p.detail.hasPrefix("Holding on \($0.name) during") }
            if let chart {
                precondition(p.offensiveUnit.contains(chart.blockerID) && p.defensiveUnit.contains(chart.defenderID))
                precondition(named!.id != p.carrierID)
            }
            calendar.calls.append(Flag(fixtureID: fixture.id, play: p.id, down: p.down, spot: p.spot, needed: p.toGo,
                quarter: p.quarter, seconds: p.seconds, offense: p.offenseID, accepted: p.kind == .offensivePenalty,
                position: named?.position.rawValue, name: named?.name, duty: chart?.duty,
                defender: chart.flatMap { people[$0.defenderID]?.name }))
        }
        let records = try JSONSerialization.jsonObject(with: encoder.encode(book.players))
        for byte in try JSONSerialization.data(withJSONObject: canonicalBox(records), options: .sortedKeys) { box.add(byte) }
        calendar.games.append(Fixture(fixtureID: fixture.id, homePoints: book.homePoints, awayPoints: book.awayPoints,
            plays: book.events.count, resultsDigest: plays.hex, boxDigest: box.hex))
    }
    output.append(calendar)
}
encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
FileHandle.standardOutput.write(try encoder.encode(output))
