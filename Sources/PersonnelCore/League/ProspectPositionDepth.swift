/// The GM's active depth chart beside a college prospect at the same position.
public struct ProspectPositionDepth {
    public let title, details: String

    public init(position: Position, club: GameClub, market: LeagueMarket, supply: DraftSupply) {
        let room = club.depth(at: position)
        let seats = position.startingJobs(in: club.plan)
        if let first = room.first {
            title = seats == 1 ? "\(position.rawValue) depth · \(first.name)" : "\(position.rawValue) depth · \(room.count) active"
        } else {
            title = "\(position.rawValue) depth · No active player"
        }
        var lines = room.prefix(seats).enumerated().map { index, player in
            "\(position.rawValue)\(index + 1) · \(player.name), age \(player.age)"
        }
        if !room.isEmpty {
            let signed = room.filter { (market.contracts[$0.id]?.years ?? 0) > 1 || market.extensions[$0.id] != nil }.count
            lines.append("\(signed) of \(room.count) active signed beyond this season")
        }
        lines.append("Draft supply · " + supply.summary)
        details = lines.joined(separator: "\n")
    }
}
