import Foundation

@testable import PersonnelCore

struct Totals: Encodable {
    var sets = 0
    var first = 0
    var expectedHundredths = 0

    mutating func record(_ reference: PressureReference) {
        sets += reference.sets
        first += reference.pressures
        expectedHundredths += Int((reference.expected * 100).rounded())
    }
}

struct Year: Encodable {
    let seed: UInt64
    let games: Int
    let rates: [String: Totals]
    let starterTackles: Int
    let startersBelowExpected: Int
    let discrepancies: [String]
}

var years = [Year]()
for argument in CommandLine.arguments.dropFirst() {
    guard let seed = UInt64(argument) else { fatalError("Provide numeric career seeds") }
    var career = Career(seed: seed)
    try career.acceptJob(career.openings[0])
    var players = [Int: Athlete]()
    while career.week <= 18 {
        for club in career.clubs { for player in club.players { players[player.id] = player } }
        try career.advanceWeek()
    }
    for club in career.clubs { for player in club.players { players[player.id] = player } }
    var rates = [String: Totals]()
    var starters = 0, below = 0
    var discrepancies = [(Double, String)]()
    for (id, line) in career.statistics.sorted(by: { $0.key < $1.key }) {
        guard let ref = line.film?.blockingReference else { continue }
        guard let player = players[id] else { fatalError("Missing position for a graded blocker") }
        rates[player.position.rawValue, default: Totals()].record(ref)
        guard player.position == .ot && ref.sets >= 250 else { continue }
        starters += 1
        if Double(ref.pressures) < ref.expected { below += 1 }
        let difference = abs(Double(ref.pressures) - ref.expected)
        let entry = "\(player.name) · \(ref.pressures) first vs \(ref.expected) expected on \(ref.sets) sets"
        discrepancies.append((difference, entry))
    }
    let games = career.schedule.filter { $0.week <= 18 && $0.played }.count
    years.append(Year(seed: seed, games: games, rates: rates, starterTackles: starters,
                      startersBelowExpected: below, discrepancies: discrepancies.sorted { $0.0 > $1.0 }.prefix(3).map { $0.1 }))
}
let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys]
print(String(decoding: try encoder.encode(years), as: UTF8.self))
