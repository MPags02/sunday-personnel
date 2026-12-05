import Foundation

struct FirstSnap: Encodable {
    let index, distance: Int
    let marker: Int?
    let pass: PassEvidence?
}

let league = Career(seed: 64513)
let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys]
for distance in [3, 5, 8, 10, 11, 21] {
    for index in 0..<2_000 {
        let home = index % 32
        let away = (index * 7 + 5) % 32
        let seed = 38_600_000 + UInt64(index)
        var game = try FootballGame(home: league.clubs[home], away: league.clubs[away], seed: seed,
                                    fourthQuarterSeconds: 28, homeDriveAt: 100 - distance, homeTimeouts: 1, homeDeficit: 6)
        guard let play = game.advance() else { fatalError("Missing opening snap") }
        let result = FirstSnap(index: index, distance: distance, marker: play.targetDefender, pass: play.pass)
        print(String(decoding: try encoder.encode(result), as: UTF8.self))
    }
}
