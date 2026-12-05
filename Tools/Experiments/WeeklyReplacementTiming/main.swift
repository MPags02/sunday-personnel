import Foundation

struct ReplacementOffers: Encodable {
    let club: Int
    let position: Position
    let openings: Int
    let offers: [MarketOffer]
}

struct Measurement: Encodable {
    let year, week, freeAgents, searches, offers: Int
    let elapsed: Double
}

let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys]
let args = CommandLine.arguments
if args.count == 4, args[1] == "prepare" {
    let id = UUID(uuidString: "00000000-0000-4000-8000-000000000445")!
    var career = Career(seed: 64511, id: id)
    let club = career.openings[1]
    try career.acceptJob(club)
    career.staffOffice?.secureJob = true
    let directory = URL(fileURLWithPath: args[2], isDirectory: true)
    guard let seasons = Int(args[3]), seasons > 1 else { fatalError("Expected multiple seasons") }

    for season in 1...seasons {
        while career.week < 5 { try career.advanceWeek() }
        if season == 1 || season == seasons {
            guard career.scheduledUpgradeReview, career.market?.phase == .season else {
                fatalError("Expected the scheduled Week 5 roster review")
            }
            try encoder.encode(career).write(to: directory.appendingPathComponent("season-\(season).json"))
            print("Captured season \(season), week \(career.week)")
        }
        if season == seasons { break }
        while !career.seasonEnded { try career.advanceWeek() }
        try career.openRetention()
        try career.openFreeAgency()
        for _ in 1...6 { try career.resolveMarketRound() }
        try career.beginDraft()
        while career.market?.phase == .draft {
            guard let choice = career.draft?.board.filter({ $0.teamID == nil }).min(by: {
                ($0.publicRank ?? Int.max, $0.id) < ($1.publicRank ?? Int.max, $1.id)
            }) else { fatalError("No prospect on the board") }
            try career.chooseProspect(choice.id)
        }
        try career.completeCampRoster(for: club)
        try career.startNextSeason()
    }
} else if args.count == 4, args[1] == "measure" {
    var career = try JSONDecoder().decode(Career.self, from: Data(contentsOf: URL(fileURLWithPath: args[2])))
    guard let ledger = career.market, career.scheduledUpgradeReview else { fatalError("Missing Week 5 market") }
    let pool = LeagueMarket.neutralListing(ledger.freeAgents)
    let start = ProcessInfo.processInfo.systemUptime
    var searches: [RivalMarketSearch] = []
    for _ in 0..<4 {
        searches = try career.rivalReplacementSearches(in: ledger, priority: pool, user: career.userClub)
    }
    let duration = (ProcessInfo.processInfo.systemUptime - start) / 4
    let offers = searches.map {
        ReplacementOffers(club: $0.club, position: $0.position, openings: $0.openings, offers: $0.candidates)
    }
    let output = URL(fileURLWithPath: args[3], isDirectory: true)
    try encoder.encode(offers).write(to: output.appendingPathComponent("offers.json"))
    try career.resolveMarketRound(settlingWaivers: true)
    try encoder.encode(career).write(to: output.appendingPathComponent("settled.json"))
    let timing = Measurement(year: career.year, week: career.week, freeAgents: pool.count,
                             searches: offers.count, offers: offers.reduce(0) { $0 + $1.offers.count }, elapsed: duration)
    print(String(decoding: try encoder.encode(timing), as: UTF8.self))
} else {
    fatalError("Usage: replacement-timing prepare DIR SEASONS or measure SNAPSHOT DIR")
}
