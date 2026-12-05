import Foundation

let encoder = JSONEncoder()
encoder.outputFormatting = .sortedKeys
var allGames = [GameRecord]()
for seed: UInt64 in [41_501, 41_519] {
    let career = Career(seed: seed)
    for fixture in career.schedule.prefix(6) {
        var game = try FootballGame(home: career.clubs[fixture.home], away: career.clubs[fixture.away],
                                    seed: seed &* 1_000 &+ UInt64(fixture.id))
        allGames.append(game.finish())
    }
}
precondition(allGames.count == 12)
precondition(allGames.contains { game in game.events.contains { $0.kind == .interception } })
FileHandle.standardOutput.write(try encoder.encode(allGames))
