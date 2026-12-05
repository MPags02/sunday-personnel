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

struct Season: Encodable {
    let seed: UInt64
    let offset: Int
    let year: Int
    let games: Int
    let passers: [Passer]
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
            let season = Season(seed: seed, offset: offset, year: year, games: games, passers: passers)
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
