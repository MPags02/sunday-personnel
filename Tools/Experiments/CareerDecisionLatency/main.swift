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
    let start = ProcessInfo.processInfo.systemUptime
    try step()
    return ProcessInfo.processInfo.systemUptime - start
}

let arguments = CommandLine.arguments
guard arguments.count == 4, let seasons = Int(arguments[1]), seasons > 0,
      let seed = UInt64(arguments[2]) else {
    fputs("Usage: career-latency SEASONS SEED SNAPSHOT\n", stderr)
    exit(2)
}
let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys]
let id = UUID(uuidString: "00000000-0000-4000-8000-000000000445")!
var career = Career(seed: seed, id: id)
let club = career.openings[1]
try career.acceptJob(club)
career.staffOffice?.secureJob = true

for season in 1...seasons {
    let year = career.year
    var weeks: [Double] = []
    while !career.seasonEnded {
        let regularSeason = career.week <= 18
        let duration = try elapsed { try career.advanceWeek() }
        if regularSeason { weeks.append(duration) }
    }
    let retention = try elapsed {
        try career.openRetention()
        try career.openFreeAgency()
    }
    var bidding: [Double] = []
    for _ in 1...6 {
        bidding.append(try elapsed { try career.resolveMarketRound() })
    }
    let freeAgents = career.market?.freeAgents.count ?? 0
    let draft = try elapsed { try career.beginDraft() }
    var picks: [Double] = []
    while career.market?.phase == .draft {
        guard let choice = career.draft?.board.filter({ $0.teamID == nil }).min(by: {
            ($0.publicRank ?? Int.max, $0.id) < ($1.publicRank ?? Int.max, $1.id)
        }) else { preconditionFailure("No prospect on the board") }
        picks.append(try elapsed { try career.chooseProspect(choice.id) })
    }
    let camp = try elapsed {
        try career.completeCampRoster(for: club)
        try career.startNextSeason()
    }
    let sample = SeasonTiming(season: season, year: year, regularWeeks: weeks, retention: retention,
                              biddingRounds: bidding, openDraft: draft, gmPicks: picks, camp: camp,
                              freeAgentsAtDraft: freeAgents)
    FileHandle.standardOutput.write(try encoder.encode(sample))
    FileHandle.standardOutput.write(Data([10]))
}
// Serialize once, outside all timed paths. The job publishes only the digest and timings.
try encoder.encode(career).write(to: URL(fileURLWithPath: arguments[3]))
