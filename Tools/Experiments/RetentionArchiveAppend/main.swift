import CryptoKit
import Foundation

enum RetirementAppendTrace {
    static var elapsed: UInt64 = 0
    static var count = 0

    static func measure(_ append: () -> Void) {
        let start = DispatchTime.now().uptimeNanoseconds
        append()
        elapsed += DispatchTime.now().uptimeNanoseconds - start
        count += 1
    }
}

struct Sample: Encodable {
    let previousCount: Int
    let clubDepartures: Int
    let unsignedDepartures: Int
    let appendMilliseconds: Double
    let retentionMilliseconds: Double
    let careerDigest: String
}

func exercise(historyCount: Int) throws -> Sample {
    let id = UUID(uuidString: "00000000-0000-4000-8000-000000000445")!
    var career = Career(seed: 471, id: id)
    try career.acceptJob(career.openings[0])
    for club in career.clubs.indices {
        for index in career.clubs[club].players.indices.prefix(2) {
            career.clubs[club].players[index].age = 45
        }
    }
    var market = career.market!
    for index in market.freeAgents.indices.prefix(48) { market.freeAgents[index].age = 45 }
    let example = market.freeAgents[0]
    let unsigned = Set(market.freeAgents.map(\.id))
    market.phase = .review
    career.market = market
    career.week = 23
    let year = career.year
    if historyCount > 0 {
        career.retirees = (0..<historyCount).map { index in
            var player = example
            player.id = 2_000_000 + index
            return RetiredPlayer(athlete: player, clubID: -1, year: year - 30 + index / 320)
        }
    }
    let archive = career.retirees ?? []
    let signed = Set(career.clubs.flatMap(\.players).map(\.id))
    RetirementAppendTrace.count = 0
    RetirementAppendTrace.elapsed = 0
    let start = DispatchTime.now().uptimeNanoseconds
    try autoreleasepool { try career.openRetention() }
    let retained = DispatchTime.now().uptimeNanoseconds - start
    let appended = career.retirees!.dropFirst(historyCount)
    let clubDepartures = appended.filter { signed.contains($0.id) }.count
    let unsignedDepartures = appended.filter { unsigned.contains($0.id) }.count
    precondition(career.retirees!.prefix(historyCount).elementsEqual(archive))
    precondition(clubDepartures > 0 && unsignedDepartures > 0 && appended.count == clubDepartures + unsignedDepartures)
    precondition(RetirementAppendTrace.count == appended.count)

    let encoder = PropertyListEncoder()
    encoder.outputFormat = .binary
    let bytes = try autoreleasepool { try encoder.encode(career) }
    let fingerprint = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
    return Sample(previousCount: historyCount, clubDepartures: clubDepartures, unsignedDepartures: unsignedDepartures,
                  appendMilliseconds: Double(RetirementAppendTrace.elapsed) / 1e6,
                  retentionMilliseconds: Double(retained) / 1e6, careerDigest: fingerprint)
}

let arguments = CommandLine.arguments
precondition(arguments.count == 3)
guard let count = Int(arguments[1]) else { fatalError("Expected a history count") }
let samples = try (0..<4).map { _ in try exercise(historyCount: count) }
try JSONEncoder().encode(samples).write(to: URL(fileURLWithPath: arguments[2]))
