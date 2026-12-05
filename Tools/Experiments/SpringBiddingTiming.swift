import Foundation

struct Search: Encodable {
    let club: Int
    let position: Position
    let openings: Int
    let offers: [MarketOffer]
    let preferences: [Double]
}

struct OfferPlan: Encodable {
    let searches: [Search]
    let inquiries: [Int: [MarketOffer]]
}

struct Measurement: Encodable {
    let year, freeAgents, searches: Int
    let rounds: [Double]
}

let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys]
let args = CommandLine.arguments

if args.count == 4, args[1] == "prepare" {
    let directory = URL(fileURLWithPath: args[2], isDirectory: true)
    guard let seasons = Int(args[3]), seasons > 1 else { fatalError("Expected multiple seasons") }
    let id = UUID(uuidString: "00000000-0000-4000-8000-000000000445")!
    var career = Career(seed: 64511, id: id)
    let club = career.openings[1]
    try career.acceptJob(club)
    career.staffOffice?.secureJob = true
    for season in 1...seasons {
        while !career.seasonEnded { try career.advanceWeek() }
        try career.openRetention()
        try career.openFreeAgency()
        if season == 1 || season == seasons {
            try encoder.encode(career).write(to: directory.appendingPathComponent("season-\(season).json"))
            print("Captured the start of spring bidding in season \(season)")
        }
        if season == seasons { break }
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
    guard let ledger = career.market, ledger.phase == .freeAgency, ledger.round == 1 else {
        fatalError("Expected the opening spring market")
    }
    let output = URL(fileURLWithPath: args[3], isDirectory: true)
    var observer = career
    let plan = try observer.rivalMarketPlan(in: ledger, priority: ledger.freeAgents, user: career.userClub, limit: 90)
    let offers = OfferPlan(searches: plan.searches.map {
        Search(club: $0.club, position: $0.position, openings: $0.openings, offers: $0.candidates, preferences: $0.preferences)
    }, inquiries: plan.inquiries)
    guard !offers.searches.isEmpty else { fatalError("Expected active spring searches") }
    try encoder.encode(offers).write(to: output.appendingPathComponent("offers.json"))
    var rounds: [Double] = []
    for _ in 1...6 {
        let start = ProcessInfo.processInfo.systemUptime
        try career.resolveMarketRound()
        rounds.append(ProcessInfo.processInfo.systemUptime - start)
    }
    try encoder.encode(career).write(to: output.appendingPathComponent("settled.json"))
    let result = Measurement(year: career.year, freeAgents: ledger.freeAgents.count, searches: offers.searches.count, rounds: rounds)
    print(String(decoding: try encoder.encode(result), as: UTF8.self))
} else {
    fatalError("Usage: spring-timing prepare DIRECTORY SEASONS or measure SNAPSHOT DIRECTORY")
}
