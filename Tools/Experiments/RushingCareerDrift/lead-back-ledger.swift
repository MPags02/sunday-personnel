import Foundation

private struct LeadBackKey: Hashable {
    let club, player, situation: Int
}

private struct LeadBackCount {
    var carries = 0
    var yards = 0
}

struct LeadBackLine: Encodable {
    let club, player, situation, carries, yards: Int
}

struct LeadBackSeason: Encodable {
    let seed: UInt64
    let season: Int
    let lines: [LeadBackLine]
}

struct LeadBackLedger {
    private var counts: [LeadBackKey: LeadBackCount] = [:]

    mutating func record(_ play: PlayEvent, player: Int) {
        precondition((1...4).contains(play.down) && play.toGo >= 0 && (0...100).contains(play.spot))
        let distance = play.toGo <= 2 ? 0 : (play.toGo <= 6 ? 1 : 2)
        let field = play.spot >= 80 ? 0 : (play.spot <= 20 ? 1 : 2)
        let key = LeadBackKey(club: play.offenseID, player: player,
                              situation: (play.down - 1) * 9 + distance * 3 + field)
        counts[key, default: .init()].carries += 1
        counts[key, default: .init()].yards += play.yards
    }

    func season(seed: UInt64, number: Int) -> LeadBackSeason {
        let lines = counts.map { key, count in
            LeadBackLine(club: key.club, player: key.player, situation: key.situation,
                         carries: count.carries, yards: count.yards)
        }.sorted { lhs, rhs in
            (lhs.club, lhs.player, lhs.situation) < (rhs.club, rhs.player, rhs.situation)
        }
        return LeadBackSeason(seed: seed, season: number, lines: lines)
    }
}
