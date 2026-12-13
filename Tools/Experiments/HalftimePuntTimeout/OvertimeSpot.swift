import Foundation

private struct RestartEvidence: Encodable {
    let seed: UInt64
    let home, away, estimatedSpot, nextSpot: Int
    let play, next: PlayEvent
}

let clubs = Career(seed: 64511).clubs
let known: [(Int, Int, UInt64)] = [
    (22, 5, 64511227), (18, 21, 64511047), (17, 0, 64511017), (0, 15, 64511000),
    (20, 3, 64511020), (7, 22, 64511007)
]
let further: [(Int, Int, UInt64)] = (0..<384).map { index in
    let home = index % clubs.count
    return (home, (home + 15) % clubs.count, UInt64(64_511_000 + index))
}
let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys]
var found = false
for (home, away, seed) in known + further {
    var match = try FootballGame(home: clubs[home], away: clubs[away], seed: seed, fourthQuarterSeconds: 1,
                                 homeDriveAt: 25, homeTimeouts: 0)
    let plays = match.finish().events.filter { $0.quarter == 5 }
    for (play, next) in zip(plays, plays.dropFirst()) where play.timeoutClock != nil {
        let runEnd = play.spot + play.yards
        guard next.spot != runEnd else { continue }
        let evidence = RestartEvidence(seed: seed, home: home, away: away,
                                       estimatedSpot: runEnd, nextSpot: next.spot, play: play, next: next)
        print(String(decoding: try encoder.encode(evidence), as: UTF8.self))
        found = true
    }
}
precondition(found, "The overtime control did not reproduce a changed restart")
