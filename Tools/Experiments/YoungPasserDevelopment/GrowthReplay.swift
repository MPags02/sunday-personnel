import Foundation

struct PassingGrowth: Encodable {
    let club, age: Int
    let power, technique, awareness: Double

    static func measure(_ passers: [Passer], opening: [Int: Athlete], retention: [Int: Athlete]) -> [Int: PassingGrowth] {
        var growth: [Int: PassingGrowth] = [:]
        for passer in passers {
            guard passer.attempts >= 200, passer.openingDepth == 1, let club = passer.openingClub,
                  passer.clubs == [club], let old = opening[passer.id], let new = retention[passer.id],
                  (22...24).contains(new.age) else { continue }
            precondition(new.age == old.age + 1)
            let change = PassingGrowth(club: club, age: new.age, power: max(0, new.skills.power - old.skills.power),
                                       technique: max(0, new.skills.technique - old.skills.technique),
                                       awareness: max(0, new.skills.awareness - old.skills.awareness))
            growth[passer.id] = change
        }
        return growth
    }

    func halfRemoved(from skills: Skills) -> Skills {
        var copy = skills
        copy.power = max(0, skills.power - power / 2)
        copy.technique = max(0, skills.technique - technique / 2)
        copy.awareness = max(0, skills.awareness - awareness / 2)
        return copy
    }
}

enum GrowthReplay {
    struct Passing: Encodable {
        var line = DropbackFilm()
        var charted = 0
        var pressured = 0
        var sacksUnderPressure = 0

        init(_ game: GameRecord, player: Int) {
            for event in game.events where event.passerID == player {
                switch event.kind {
                case .completion, .incompletion, .interception, .sack, .scramble:
                    line.add(event)
                    if let pass = event.pass {
                        charted += 1
                        if pass.chartedPressure {
                            pressured += 1
                            if event.kind == .sack { sacksUnderPressure += 1 }
                        }
                    }
                default: continue
                }
            }
            let official = game.players[player] ?? PlayerLine()
            precondition(line.attempts == official.attempts && line.completions == official.completions
                         && line.passingYards == official.passYards && line.passingTD == official.passTD
                         && line.interceptions == official.interceptions && line.sacks == official.sacksTaken
                         && line.sackYards == (official.sackLoss?.yards ?? 0))
        }
    }

    struct Pair: Encodable {
        let fixture, week, player, club, opponent: Int
        let fixtureSeed: UInt64
        let gradeChange: Double
        let control, halfGrowth: Passing
    }

    struct Year: Encodable {
        let seed: UInt64
        let offset, year: Int
        let eligible: [Int: PassingGrowth]
        let pairs: [Pair]
        let unchangedFixtures: Int
    }

    private static var eligible: [Int: PassingGrowth] = [:]
    private static var pairs: [Pair] = []
    private static var unchangedFixtures = 0

    static func startSeason(previous: [Int: PassingGrowth], opening: [Int: Athlete],
                            depth: [Int: (club: Int, slot: Int)]) {
        eligible = previous.filter { id, change in
            opening[id]?.age == change.age && depth[id]?.club == change.club && depth[id]?.slot == 1
        }
        pairs = []
        unchangedFixtures = 0
    }

    static func observe(_ original: GameRecord, home: GameClub, away: GameClub, seed: UInt64,
                        roof: StadiumRoof, fixture: Int, week: Int) throws {
        let clubs = [home, away]
        let candidates = clubs.enumerated().compactMap { side, club -> (Int, Athlete, PassingGrowth)? in
            guard let passer = club.depth(at: .qb).first, passer.weeksOut == 0,
                  let change = eligible[passer.id], change.club == club.id else { return nil }
            return (side, passer, change)
        }
        guard !candidates.isEmpty else { return }
        let replay = try match(home: home, away: away, seed: seed, roof: roof, original: original)
        precondition(original == replay, "Unchanged replay differs at fixture \(fixture)")
        unchangedFixtures += 1
        for (side, passer, change) in candidates {
            var adjusted = clubs
            let index = adjusted[side].players.firstIndex { $0.id == passer.id }!
            let reduced = change.halfRemoved(from: passer.skills)
            adjusted[side].players[index].skills = reduced
            var restored = adjusted
            restored[side].players[index].skills = passer.skills
            precondition(restored == clubs)
            let game = try match(home: adjusted[0], away: adjusted[1], seed: seed, roof: roof, original: original)
            pairs.append(Pair(fixture: fixture, week: week, player: passer.id, club: clubs[side].id,
                              opponent: clubs[1 - side].id, fixtureSeed: seed,
                              gradeChange: reduced.grade(at: .qb) - passer.skills.grade(at: .qb),
                              control: Passing(original, player: passer.id), halfGrowth: Passing(game, player: passer.id)))
        }
    }

    private static func match(home: GameClub, away: GameClub, seed: UInt64, roof: StadiumRoof,
                              original: GameRecord) throws -> GameRecord {
        var game = try FootballGame(home: home, away: away, seed: seed, roof: roof)
        var replay = game.finish()
        replay.fileSchemeFilm(home: home.plan, away: away.plan)
        replay.playedFixture = original.playedFixture
        return replay
    }

    static func write(seed: UInt64, offset: Int, year: Int, encoder: JSONEncoder) throws {
        let path = ProcessInfo.processInfo.environment["GROWTH_REPLAY_LEDGER"]!
        let output = try FileHandle(forWritingTo: URL(fileURLWithPath: path))
        defer { try? output.close() }
        try output.seekToEnd()
        let sample = Year(seed: seed, offset: offset, year: year, eligible: eligible,
                          pairs: pairs, unchangedFixtures: unchangedFixtures)
        try output.write(contentsOf: try encoder.encode(sample))
        try output.write(contentsOf: Data([10]))
    }
}
