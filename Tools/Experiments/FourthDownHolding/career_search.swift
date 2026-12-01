import Foundation
import PersonnelCore

struct Holding: Decodable { let traceHoldingKind: PlayKind?; let traceHoldingGain: Int? }
struct Witness: Codable {
    let seed: UInt64
    let club, week, play, offense, down, toGo, spot, originalGain: Int
    let originalKind, flag: String
    let outcome, nextPlay: String?
}
let enc = JSONEncoder(), dec = JSONDecoder()
var saved = [Witness]()
for arg in CommandLine.arguments.dropFirst() {
    let seed = UInt64(arg)!
    var league = try Career.firstAppointment(seed: seed)
    try league.acceptJob(league.openings[0])
    var weeks = Set<Int>()
    while !league.seasonEnded {
        try league.advanceWeek()
        guard let book = league.latestGame, case let .scheduled(_, week, _) = book.playedFixture,
              weeks.insert(week).inserted else { continue }
        for (index,p) in book.events.enumerated() where p.down == 4 && p.kind == .offensivePenalty && p.detail.hasPrefix("Holding") {
            let call = try dec.decode(Holding.self, from: enc.encode(p))
            guard let kind = call.traceHoldingKind, let gain = call.traceHoldingGain else { continue }
            let next = index + 1 < book.events.count ? book.events[index + 1] : nil
            let drive = book.events[(index + 1)...].prefix { $0.offenseID == p.offenseID }
            let score = drive.first { $0.points > 0 }
            saved.append(Witness(seed: seed, club: league.userClub!, week: week, play: p.id, offense: p.offenseID,
                down: p.down, toGo: p.toGo, spot: p.spot, originalGain: gain, originalKind: kind.rawValue,
                flag: p.detail, outcome: score.map { "\($0.kind.rawValue) for \($0.points) points" },
                nextPlay: next?.kind.rawValue))
        }
    }
}
enc.outputFormatting = [.prettyPrinted,.sortedKeys]
FileHandle.standardOutput.write(try enc.encode(saved))
