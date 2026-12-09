@main
enum WirePeopleProbe {
    static func fixture(retiredCount: Int) throws -> (Career, [Int], [Int]) {
        var game = Career(seed: 4812)
        try game.acceptJob(game.openings[1])
        let roster = game.clubs.flatMap(\.players)
        let retired = (0..<retiredCount).map { index in
            var player = roster[index % roster.count]
            player.id = 100_000 + index
            return RetiredPlayer(athlete: player, clubID: 0, year: game.year - index % 30)
        }
        var duplicate = retired[0].athlete
        duplicate.name = "Last retired record"
        game.retirees = retired + [RetiredPlayer(athlete: duplicate, clubID: 0, year: game.year)]
        let historicalID = 200_000
        let rows = [
            PlayerSeason(year: game.year - 3, club: 0, line: PlayerLine(), name: "Archived player", position: nil),
            PlayerSeason(year: game.year - 2, club: 1, line: PlayerLine(), name: nil, position: .qb),
        ]
        game.historyArchive.filed[historicalID] = FiledPlayerSeasons(rows)
        let active = Array(roster.prefix(12).map(\.id))
        let mixed = active + Array(retired.prefix(12).map(\.id)) + [historicalID, -1, retired[0].id, active[0]]
        return (game, active, mixed)
    }

    static func confirm(_ lhs: WirePeople, _ rhs: WirePeople) {
        precondition(lhs.known.chips == rhs.known.chips && lhs.known.clubs == rhs.known.clubs)
        precondition(Set(lhs.names.keys) == Set(rhs.names.keys))
        for (id, name) in lhs.names {
            precondition(rhs.names[id]?.name == name.name && rhs.names[id]?.position == name.position)
        }
    }

    static func milliseconds(_ duration: Duration) -> Double {
        let parts = duration.components
        return Double(parts.seconds) * 1_000 + Double(parts.attoseconds) / 1e15
    }

    static func main() async throws {
        let old = ReleasedWireReader(), new = UpdatedWireReader()
        let timer = ContinuousClock()
        for retired in [72, 7_717] {
            let (game, active, mixed) = try fixture(retiredCount: retired)
            let original = await old.wirePeople(in: game, players: mixed)
            let revised = await new.wirePeople(in: game, players: mixed)
            confirm(original, revised)
            precondition(revised.names[100_000]?.name == "Last retired record")
            precondition(revised.names[200_000]?.name == "Archived player")
            precondition(revised.names[200_000]?.position == .qb && revised.names[-1] == nil)
            for (label, ids) in [("active", active), ("mixed", mixed)] {
                var baseline: [Double] = [], updated: [Double] = []
                let expected = await old.wirePeople(in: game, players: ids)
                for index in 0..<40 {
                    let order = index.isMultiple(of: 2) ? [true, false] : [false, true]
                    for released in order {
                        let start = timer.now
                        let result = released
                            ? await old.wirePeople(in: game, players: ids)
                            : await new.wirePeople(in: game, players: ids)
                        let elapsed = milliseconds(start.duration(to: timer.now))
                        confirm(expected, result)
                        if released { baseline.append(elapsed) } else { updated.append(elapsed) }
                    }
                }
                print("\(retired),\(label),\(baseline.sorted()[19]),\(updated.sorted()[19])")
            }
        }
    }
}
