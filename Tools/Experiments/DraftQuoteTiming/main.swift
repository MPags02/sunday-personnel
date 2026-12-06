import Foundation

struct SeasonTiming: Encodable {
    let season: Int
    let year: Int
    let regularWeeks: [Double]
    let retention: Double
    let biddingRounds: [Double]
    let openDraft: Double
    let gmPicks: [Double]
    let camp: Double
    let freeAgentsAtDraft: Int
}

func elapsed(_ step: () throws -> Void) rethrows -> Double {
    let start = DispatchTime.now().uptimeNanoseconds
    try step()
    return Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000_000
}

func draftPicks(for career: inout Career) throws -> [Double] {
    var picks: [Double] = []
    while career.market?.phase == .draft {
        guard let choice = career.draft?.board.filter({ $0.teamID == nil }).min(by: {
            ($0.publicRank ?? Int.max, $0.id) < ($1.publicRank ?? Int.max, $1.id)
        }) else { preconditionFailure("No prospect on the board") }
        let cursor = career.draft?.cursor
        picks.append(try elapsed { try autoreleasepool { try career.chooseProspect(choice.id) } })
        guard career.market?.phase != .draft || career.draft?.cursor != cursor else {
            preconditionFailure("The requested prospect did not advance the draft")
        }
    }
    return picks
}

private func offseason(for game: inout Career) throws -> [Double] {
    precondition(game.seasonEnded && game.market?.phase == .review)
    guard let club = game.userClub else { preconditionFailure("The offseason checkpoint has no GM club") }
    let endYear = game.year
    let retention = try elapsed { try autoreleasepool { try game.openRetention() } }
    let market = try elapsed { try autoreleasepool { try game.openFreeAgency() } }
    let bidding = try elapsed {
        for _ in 1...6 { try autoreleasepool { try game.resolveMarketRound() } }
    }
    let openDraft = try elapsed { try autoreleasepool { try game.beginDraft() } }
    let picks = try elapsed { _ = try draftPicks(for: &game) }
    let exhibitions = try elapsed { try autoreleasepool { try game.finishPreseason() } }
    let cutdown = try elapsed { try autoreleasepool { try game.completeCampRoster(for: club) } }
    let rollover = try elapsed { try autoreleasepool { try game.startNextSeason() } }
    precondition(game.year == endYear + 1 && game.week == 1 && game.market?.phase == .season && !game.seasonEnded)
    return [retention, market, bidding, openDraft, picks, exhibitions, cutdown, rollover]
}

private func resumeBenchmark(_ arguments: [String]) throws {
    let phase = arguments[2]
    var game = try JSONDecoder().decode(Career.self, from: Data(contentsOf: URL(fileURLWithPath: arguments[3])))
    let timings: [Double]
    switch phase {
    case "week", "scheduled":
        let openingWeek = phase == "scheduled" ? 5 : 8
        precondition(game.week == openingWeek && !game.seasonEnded)
        precondition(game.scheduledUpgradeReview == (phase == "scheduled"))
        let week = try elapsed { try autoreleasepool { try game.advanceWeek() } }
        precondition(game.week == openingWeek + 1)
        timings = [week]
    case "spring":
        precondition(game.market?.phase == .freeAgency)
        timings = try (1...6).map { _ in try elapsed { try autoreleasepool { try game.resolveMarketRound() } } }
    case "offseason":
        timings = try offseason(for: &game)
    case "draft":
        precondition(game.market?.phase == .draft)
        timings = try draftPicks(for: &game)
    default:
        fatalError("Unknown benchmark phase \(phase)")
    }
    guard !timings.isEmpty, timings.allSatisfy({ $0.isFinite && $0 > 0 }) else {
        fatalError("Invalid \(phase) samples before writing: \(timings)")
    }

    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    try encoder.encode(game).write(to: URL(fileURLWithPath: arguments[4]))
    let timingURL = URL(fileURLWithPath: arguments[5])
    let data = try encoder.encode(timings)
    try data.write(to: timingURL, options: .atomic)
    guard try JSONDecoder().decode([Double].self, from: Data(contentsOf: timingURL)) == timings else {
        fatalError("Saved \(phase) timings did not round-trip")
    }
}

let arguments = CommandLine.arguments
if arguments.count == 6 && arguments[1] == "resume" {
    try resumeBenchmark(arguments)
    exit(0)
}

let weeklyOnly = arguments.count == 5 && arguments[4] == "weekly-only"
let marketOnly = arguments.count == 5 && arguments[4] == "market-only"
let offseasonOnly = arguments.count == 5 && arguments[4] == "offseason-only"
guard (arguments.count == 4 || weeklyOnly || marketOnly || offseasonOnly), let seasons = Int(arguments[1]), seasons > 0,
      let seed = UInt64(arguments[2]) else {
    fputs("Usage: career-latency SEASONS SEED CHECKPOINT_DIRECTORY\n", stderr)
    exit(2)
}
let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys]
let id = UUID(uuidString: "00000000-0000-4000-8000-000000000445")!
var career = Career(seed: seed, id: id)
let club = career.openings[1]
try career.acceptJob(club)
career.staffOffice?.secureJob = true

func save(_ game: Career, phase: String) throws {
    let checkpoint = URL(fileURLWithPath: arguments[3], isDirectory: true)
        .appendingPathComponent("\(phase).json")
    try autoreleasepool { try encoder.encode(game).write(to: checkpoint) }
}

for season in 1...seasons {
    let year = career.year
    var weeks: [Double] = []
    while !career.seasonEnded {
        if season == seasons {
            if (weeklyOnly || marketOnly) && career.week == 5 { try save(career, phase: "scheduled") }
            if !offseasonOnly && career.week == 8 {
                try save(career, phase: "week")
                if weeklyOnly {
                    print("Week 8 has \(career.lostStarterReviews.count) rivals reviewing injured starters and \(career.market?.freeAgents.count ?? 0) free agents.")
                    exit(0)
                }
            }
        }
        let regularSeason = career.week <= 18
        let duration = try elapsed { try autoreleasepool { try career.advanceWeek() } }
        if regularSeason { weeks.append(duration) }
    }
    if offseasonOnly {
        if season == seasons {
            precondition(career.market?.phase == .review)
            try save(career, phase: "offseason")
            break
        }
        _ = try offseason(for: &career)
        if season.isMultiple(of: 5) { print("Prepared offseason after season \(season)") }
        continue
    }

    let retention = try elapsed {
        try career.openRetention()
        try career.openFreeAgency()
    }
    if season == seasons {
        try save(career, phase: "spring")
        if marketOnly { break }
    }
    var bidding: [Double] = []
    for _ in 1...6 {
        bidding.append(try elapsed { try career.resolveMarketRound() })
    }
    let freeAgents = career.market?.freeAgents.count ?? 0
    let draft = try elapsed { try career.beginDraft() }
    if season == seasons {
        precondition(career.market?.phase == .draft)
        try save(career, phase: "draft")
        break
    }
    let picks = try draftPicks(for: &career)
    let camp = try elapsed {
        try career.finishPreseason()
        try career.completeCampRoster(for: club)
        try career.startNextSeason()
    }
    let sample = SeasonTiming(season: season, year: year, regularWeeks: weeks, retention: retention,
                              biddingRounds: bidding, openDraft: draft, gmPicks: picks, camp: camp,
                              freeAgentsAtDraft: freeAgents)
    FileHandle.standardOutput.write(try encoder.encode(sample))
    FileHandle.standardOutput.write(Data([10]))
}
