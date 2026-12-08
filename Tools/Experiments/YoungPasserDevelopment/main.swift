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

struct TargetCompletions: Encodable {
    var attempts = 0
    var completions = 0
}

func chartedDepth(spike: Bool, discarded: Bool, targeted: Bool, airYards: Int?) -> String {
    if spike { return "Spike" }
    if discarded { return "Throwaway" }
    guard targeted else { return "No named target" }
    guard let airYards else { return "Unknown depth" }
    switch airYards {
    case ..<0: return "Behind the line"
    case 0...9: return "0–9 yards"
    case 10...19: return "10–19 yards"
    case 20...29: return "20–29 yards"
    default: return "30+ yards"
    }
}

enum PasserFilmAudit {
    static var games = 0
    static var splits: [Int: [String: DropbackFilm]] = [:]
    static var targetSplits: [Int: [String: TargetCompletions]] = [:]

    static func record(_ game: GameRecord) {
        guard case .scheduled(_, let week, _) = game.playedFixture, (1...18).contains(week) else {
            fatalError("The target chart needs a regular-season fixture week")
        }
        let parity = week.isMultiple(of: 2) ? "even" : "odd"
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
            switch play.kind {
            case .completion, .incompletion, .interception:
                let depth = chartedDepth(spike: play.spike == true, discarded: play.pass?.result == .thrownAway,
                                         targeted: play.targetID != nil, airYards: play.pass?.targetAirYards)
                let targetKey = "\(pressure) · \(down) · \(depth) · \(parity)"
                targetSplits[passer, default: [:]][targetKey, default: .init()].attempts += 1
                if play.kind == .completion {
                    targetSplits[passer, default: [:]][targetKey, default: .init()].completions += 1
                }
            default:
                break
            }
        }
    }

    static func checkedTargets(for passers: [Passer]) -> [Int: [String: TargetCompletions]] {
        var observed: [Int: [String: TargetCompletions]] = [:]
        for passer in passers {
            let chart = targetSplits[passer.id] ?? [:]
            precondition(chart.values.reduce(0, { $0 + $1.attempts }) == passer.attempts)
            precondition(chart.values.reduce(0, { $0 + $1.completions }) == passer.completions)
            if !chart.isEmpty { observed[passer.id] = chart }
        }
        return observed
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
    let targetFilm: [Int: [String: TargetCompletions]]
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

    for offset in 0..<seasons {
        PasserFilmAudit.games = 0
        PasserFilmAudit.splits.removeAll(keepingCapacity: true)
        PasserFilmAudit.targetSplits.removeAll(keepingCapacity: true)
        let opening = quarterbacks(career)
        var openingDepth: [Int: (club: Int, slot: Int)] = [:]
        for club in career.clubs {
            for (index, passer) in club.depth(at: .qb).enumerated() {
                openingDepth[passer.id] = (club.id, index + 1)
            }
        }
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
            let passers = passerLines(finished, opening: opening, lastSeen: lastSeen, openingDepth: openingDepth,
                                      afterAnnual: next ? quarterbacks(career) : [:])
            let film = PasserFilmAudit.checkedFilm(for: passers, games: games)
            let targets = PasserFilmAudit.checkedTargets(for: passers)
            let season = Season(seed: seed, offset: offset, year: year, games: games, passers: passers,
                                dropbackFilm: film, targetFilm: targets)
            print(String(decoding: try encoder.encode(season), as: UTF8.self))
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
