import Foundation

struct Passer: Encodable {
    let id: Int
    let age: Int
    let rookie: Bool
    let draftRound: Int?
    let openingOverall: Int?
    let openingClub: Int?
    let openingDepth: Int?
    let closingOverall: Int
    let afterAnnualOverall: Int?
    let clubs: [Int]
    let attempts: Int
    let completions: Int
    let passingYards: Int
    let passingTD: Int
    let interceptions: Int
    let sacks: Int
    let sackYards: Int
}

struct DropbackFilm: Encodable {
    var attempts = 0, completions = 0, passingYards = 0, passingTD = 0, interceptions = 0
    var sacks = 0, sackYards = 0, scrambles = 0, throwaways = 0, otherPassOutcomes = 0

    mutating func add(_ play: PlayEvent) {
        switch play.kind {
        case .completion:
            attempts += 1
            completions += 1
            passingYards += play.yards
            if play.points >= 6 && play.contactFumble == nil { passingTD += 1 }
        case .incompletion:
            attempts += 1
        case .interception:
            attempts += 1
            interceptions += 1
        case .sack:
            sacks += 1
            sackYards += max(0, -play.yards)
        case .scramble:
            scrambles += 1
        default:
            otherPassOutcomes += 1
        }
        if play.pass?.result == .thrownAway, play.kind == .incompletion { throwaways += 1 }
    }
}

enum PasserFilmAudit {
    static var games = 0
    static var splits: [Int: [String: DropbackFilm]] = [:]

    static func record(_ game: GameRecord) {
        games += 1
        for play in game.events {
            guard let passer = play.passerID else { continue }
            let pressure: String
            let depth: String
            if play.spike == true {
                pressure = "spike"
                depth = "no read"
            } else if let pass = play.pass {
                pressure = pass.chartedPressure ? "pressure" : "charted clean"
                depth = pass.lookedDeep ? "deep read" : "other read"
            } else {
                switch play.kind {
                case .completion, .incompletion, .interception, .sack, .scramble:
                    pressure = "uncharted"
                    depth = "no read"
                default:
                    continue
                }
            }
            let down: String
            if play.down <= 2 { down = "early down" }
            else if play.toGo >= 7 { down = "third or fourth and 7+" }
            else { down = "other late down" }
            let key = "\(pressure) · \(down) · \(depth)"
            splits[passer, default: [:]][key, default: .init()].add(play)
        }
    }

    static func checkedFilm(for passers: [Passer], games scheduled: Int) -> [Int: [String: DropbackFilm]] {
        precondition(games == scheduled, "Film must cover every played regular-season fixture")
        var observed: [Int: [String: DropbackFilm]] = [:]
        for passer in passers {
            let record = splits[passer.id, default: [:]]
            let stats: [(KeyPath<DropbackFilm, Int>, Int)] = [
                (\.attempts, passer.attempts), (\.completions, passer.completions),
                (\.passingYards, passer.passingYards), (\.passingTD, passer.passingTD),
                (\.interceptions, passer.interceptions), (\.sacks, passer.sacks), (\.sackYards, passer.sackYards)
            ]
            for (column, expected) in stats {
                let actual = record.values.reduce(0) { $0 + $1[keyPath: column] }
                if actual != expected {
                    fatalError("Passer \(passer.id) film total \(column): expected \(expected), observed \(actual)")
                }
            }
            if !record.isEmpty { observed[passer.id] = record }
        }
        return observed
    }
}

struct Season: Encodable {
    let seed: UInt64
    let offset: Int
    let year: Int
    let games: Int
    let passers: [Passer]
    let dropbackFilm: [Int: [String: DropbackFilm]]
}

func quarterbacks(_ career: Career) -> [Int: Athlete] {
    career.currentPersonnel().mapValues(\.player).filter { $0.value.position == .qb }
}

func passerLines(_ career: Career, opening: [Int: Athlete], lastSeen: [Int: Athlete],
                 openingDepth: [Int: (club: Int, slot: Int)], afterAnnual: [Int: Athlete]) -> [Passer] {
    let splits = career.teamStatistics ?? [:]
    let lost = career.statistics.filter { $0.value.attempts >= 200 && lastSeen[$0.key] == nil }
    precondition(lost.isEmpty, "Every qualified passer must have a roster identity")
    return lastSeen.keys.sorted().map { id in
        let athlete = lastSeen[id]!
        let line = career.statistics[id] ?? PlayerLine()
        precondition(line.sacksTaken == 0 || line.sackLoss?.count == line.sacksTaken,
                     "A new career must chart all sack yardage")
        let clubs = splits.filter { ($0.value[id]?.attempts ?? 0) > 0 }.keys.sorted()
        let college = career.draftArchive?[id]
        return Passer(id: id, age: athlete.age, rookie: college?.collegeClassYear == career.year,
                      draftRound: college?.draftSlot.map { ($0 - 1) / 32 + 1 },
                      openingOverall: opening[id]?.grade, openingClub: openingDepth[id]?.club,
                      openingDepth: openingDepth[id]?.slot, closingOverall: athlete.grade,
                      afterAnnualOverall: afterAnnual[id]?.grade, clubs: clubs,
                      attempts: line.attempts, completions: line.completions,
                      passingYards: line.passYards, passingTD: line.passTD,
                      interceptions: line.interceptions, sacks: line.sacksTaken,
                      sackYards: line.sackLoss?.yards ?? 0)
    }
}

func run(seed: UInt64, seasons: Int) throws {
    let identifier = UUID(uuidString: "00000000-0000-4000-8000-000000000390")!
    var career = Career(seed: seed, id: identifier)
    let user = career.openings[1]
    try career.acceptJob(user)
    career.staffOffice?.secureJob = true
    let encoder = JSONEncoder()
    encoder.outputFormatting = .sortedKeys
    var previousGrowth: [Int: PassingGrowth] = [:]

    for offset in 0..<seasons {
        PasserFilmAudit.games = 0
        PasserFilmAudit.splits.removeAll(keepingCapacity: true)
        let opening = quarterbacks(career)
        var openingDepth: [Int: (club: Int, slot: Int)] = [:]
        for club in career.clubs {
            for (index, passer) in club.depth(at: .qb).enumerated() {
                openingDepth[passer.id] = (club.id, index + 1)
            }
        }
        GrowthReplay.startSeason(previous: previousGrowth, opening: opening, depth: openingDepth)
        var lastSeen = opening
        var step = "regular season"
        do {
            while career.week <= 18 {
                try career.advanceWeek()
                lastSeen.merge(quarterbacks(career)) { _, current in current }
            }
            let year = career.year
            let games = career.schedule.filter { $0.week <= 18 && $0.played }.count
            precondition(games == 272, "A regular season must contain 272 games")
            let next = offset + 1 < seasons
            // Keep the season statistics and draft class before the offseason updates age and skill.
            let finished = career
            if next {
                step = "playoffs"
                while !career.seasonEnded { try career.advanceWeek() }
                step = "retention and annual development"
                try career.openRetention()
            }
            let atRetention = next ? quarterbacks(career) : [:]
            let passers = passerLines(finished, opening: opening, lastSeen: lastSeen, openingDepth: openingDepth,
                                      afterAnnual: atRetention)
            let film = PasserFilmAudit.checkedFilm(for: passers, games: games)
            let season = Season(seed: seed, offset: offset, year: year, games: games, passers: passers, dropbackFilm: film)
            print(String(decoding: try encoder.encode(season), as: UTF8.self))
            try GrowthReplay.write(seed: seed, offset: offset, year: year, encoder: encoder)
            previousGrowth = PassingGrowth.measure(passers, opening: opening, retention: atRetention)
            guard next else { continue }

            step = "free agency"
            try career.openFreeAgency()
            try career.resolveMarketRound()
            step = "draft"
            try career.beginDraft()
            while career.market?.phase == .draft {
                guard let next = career.draft?.board.filter({ $0.teamID == nil }).min(by: {
                    ($0.publicRank ?? $0.id, $0.id) < ($1.publicRank ?? $1.id, $1.id)
                }) else { preconditionFailure("No prospect on the clock") }
                try career.chooseProspect(next.id)
            }
            step = "camp and rollover"
            try career.completeCampRoster(for: user)
            try career.startNextSeason()
        } catch {
            let details = "seed \(seed), played season \(offset + 1), \(step): \(error)\n"
            FileHandle.standardError.write(Data(details.utf8))
            throw error
        }
    }
}

for argument in CommandLine.arguments.dropFirst() {
    guard let seed = UInt64(argument) else { fatalError("Invalid season seed") }
    try run(seed: seed, seasons: 9)
}
