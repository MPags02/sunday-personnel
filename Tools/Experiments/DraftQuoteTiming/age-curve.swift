import Foundation

let benchmarkID = UUID(uuidString: "00000000-0000-4000-8000-000000000445")!
let checkpoints = Set([1, 10, 20, 30])

struct Timing: Codable {
    let year, week, freeAgents, injuryReviewClubs: Int
    let steps: [String: Double]
    let gmPicks: [Double]
}

func elapsed(_ step: () throws -> Void) rethrows -> Double {
    let start = DispatchTime.now().uptimeNanoseconds
    try autoreleasepool { try step() }
    return Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000_000
}

func completeOffseason(_ game: inout Career) throws -> (steps: [String: Double], gmPicks: [Double]) {
    precondition(game.seasonEnded && game.market?.phase == .review)
    let club = game.userClub!
    let finalYear = game.year
    var steps: [String: Double] = [:]
    var picks: [Double] = []
    steps["retention"] = try elapsed { try game.openRetention() }
    steps["openFreeAgency"] = try elapsed { try game.openFreeAgency() }
    steps["sixBiddingRounds"] = try elapsed {
        for _ in 1...6 { try autoreleasepool { try game.resolveMarketRound() } }
    }
    steps["openDraft"] = try elapsed { try game.beginDraft() }
    steps["gmDraft"] = try elapsed {
        while game.market?.phase == .draft {
            guard let choice = game.draft?.board.filter({ $0.teamID == nil }).min(by: {
                ($0.publicRank ?? Int.max, $0.id) < ($1.publicRank ?? Int.max, $1.id)
            }) else { preconditionFailure("No prospect on the board") }
            let cursor = game.draft?.cursor
            picks.append(try elapsed { try game.chooseProspect(choice.id) })
            precondition(game.market?.phase != .draft || game.draft?.cursor != cursor)
        }
    }
    steps["exhibitions"] = try elapsed { try game.finishPreseason() }
    steps["cutdown"] = try elapsed { try game.completeCampRoster(for: club) }
    steps["openingDay"] = try elapsed { try game.startNextSeason() }
    precondition(game.year == finalYear + 1 && game.week == 1 && game.market?.phase == .season && !game.seasonEnded)
    return (steps, picks)
}

func prepare(in directory: URL) throws {
    var career = Career(seed: 64511, id: benchmarkID)
    try career.acceptJob(career.openings[1])
    career.staffOffice?.secureJob = true

    func writeCheckpoint(season: Int, phase: String) throws {
        let location = directory.appendingPathComponent("age-\(season)/\(phase)", isDirectory: true)
        try autoreleasepool { try CareerDisk(directory: location).save(career) }
    }

    for season in 1...30 {
        while !career.seasonEnded {
            if checkpoints.contains(season) {
                if career.week == 5 { try writeCheckpoint(season: season, phase: "scheduled") }
                if career.week == 8 { try writeCheckpoint(season: season, phase: "injuryReview") }
            }
            try autoreleasepool { try career.advanceWeek() }
        }
        if checkpoints.contains(season) {
            try writeCheckpoint(season: season, phase: "offseason")
            print("Prepared three packed checkpoints after advancing through season \(season)")
        }
        if season < 30 { _ = try completeOffseason(&career) }
    }
}

func measure(_ arguments: [String]) throws {
    let phase = arguments[2]
    let directory = URL(fileURLWithPath: arguments[3], isDirectory: true)
    let opened = try CareerDisk(directory: directory).resume(benchmarkID)
    precondition(opened.notice == nil, "The measured checkpoint needed recovery")
    var game = opened.career
    let year = game.year, week = game.week
    let freeAgents = game.market?.freeAgents.count ?? 0
    let injuryReviewClubs = game.lostStarterReviews.count
    let steps: [String: Double]
    let picks: [Double]
    if phase == "offseason" {
        (steps, picks) = try completeOffseason(&game)
    } else {
        let scheduled = phase == "scheduled"
        precondition(scheduled || phase == "injuryReview")
        precondition(game.market?.phase == .season && !game.seasonEnded && week == (scheduled ? 5 : 8))
        precondition(game.scheduledUpgradeReview == scheduled, "Weekly checkpoint must have the expected review")
        steps = ["advanceWeek": try elapsed { try game.advanceWeek() }]
        picks = []
        precondition(game.year == year && game.week == week + 1)
    }

    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    let timing = Timing(year: year, week: week, freeAgents: freeAgents, injuryReviewClubs: injuryReviewClubs,
                        steps: steps, gmPicks: picks)
    try autoreleasepool {
        try encoder.encode(game).write(to: URL(fileURLWithPath: arguments[4]))
    }
    try encoder.encode(timing).write(to: URL(fileURLWithPath: arguments[5]))
}

let arguments = CommandLine.arguments
if arguments.count == 3 && arguments[1] == "prepare" {
    try prepare(in: URL(fileURLWithPath: arguments[2], isDirectory: true))
} else if arguments.count == 6 && arguments[1] == "measure" {
    try measure(arguments)
} else {
    fatalError("Use age-curve prepare DIRECTORY or age-curve measure PHASE CHECKPOINT RESULT TIMING")
}
