import Foundation
@testable import PersonnelCore

// Write every event, including kicks, penalties, clock decisions and injuries.
// Once an event changes, the two teams may face different downs for the rest of the game.
let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys]
let target = URL(fileURLWithPath: CommandLine.arguments[1])
FileManager.default.createFile(atPath: target.path, contents: nil)
let file = try FileHandle(forWritingTo: target)
try file.truncate(atOffset: 0)
defer { try? file.close() }
for argument in CommandLine.arguments.dropFirst(2) {
    let seed = Int(argument)!
    let league = Career(seed: UInt64(seed))
    for fixture in league.schedule {
        var game = try FootballGame(home: league.clubs[fixture.home], away: league.clubs[fixture.away],
                                    seed: UInt64(seed * 1000 + fixture.id))
        var calls: [Int:UInt64] = [:]
        game.observePass = { _, id, _, draw in calls[id] = draw }
        var text = ""
        for play in game.finish().events {
            let data = try encoder.encode(play)
            let digest = data.reduce(UInt64(14695981039346656037)) { ($0 ^ UInt64($1)) &* 1099511628211 }
            let pass = play.pass
            let fields: [String] = [String(seed), String(fixture.id), String(play.id), String(digest,radix:16),
                pass?.result.rawValue ?? "-", pass?.pressured == true ? "1" : "0", String(play.yards),
                String(play.points), String(play.passerID ?? 0), String(calls[play.id] ?? 0),
                String(play.down), String(play.toGo), String(play.spot), String(play.quarter), String(play.seconds)]
            text += fields.joined(separator:"\t") + "\n"
        }
        try file.write(contentsOf: Data(text.utf8))
    }
}
