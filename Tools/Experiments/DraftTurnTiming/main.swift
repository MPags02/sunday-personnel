import Foundation

#if !canImport(ObjectiveC)
func autoreleasepool<T>(invoking body: () throws -> T) rethrows -> T {
    try body()
}
#endif

struct DraftTurn: Encodable {
    let slot: Int
    let elapsed: UInt64
    let final: Bool
    let phases: [String: DraftTurnProfile.Measurement]
}

struct FinishedDraft: Encodable {
    let picks: [Int]
    let turns: [DraftTurn]
}

struct SellerDeskTrial: Encodable {
    let elapsed: UInt64
    let playersMoved: Int
}

func pickThroughDraft(_ career: inout Career, observing: Bool = false) throws -> [DraftTurn] {
    var turns: [DraftTurn] = []
    while career.market?.phase == .draft {
        guard let board = career.draft, let choice = board.board.lazy.filter({ $0.teamID == nil }).min(by: {
            ($0.publicRank ?? Int.max, $0.id) < ($1.publicRank ?? Int.max, $1.id)
        }) else { preconditionFailure("No player available on the draft board") }
        if observing { DraftTurnProfile.beginTurn() }
        let started = DispatchTime.now().uptimeNanoseconds
        try autoreleasepool { try career.chooseProspect(choice.id) }
        let elapsed = DispatchTime.now().uptimeNanoseconds - started
        if observing {
            turns.append(DraftTurn(slot: board.cursor + 1, elapsed: elapsed, final: career.market?.phase == .camp,
                                   phases: DraftTurnProfile.endTurn()))
        }
        precondition(career.market?.phase != .draft || career.draft?.cursor != board.cursor)
    }
    precondition(career.market?.phase == .camp && (!observing || turns.last?.final == true))
    return turns
}

let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys]
let arguments = CommandLine.arguments

if arguments.count == 3 && arguments[1] == "prepare" {
    let directory = URL(fileURLWithPath: arguments[2], isDirectory: true)
    let id = UUID(uuidString: "00000000-0000-4000-8000-000000000445")!
    var career = Career(seed: 64511, id: id)
    let club = career.openings[1]
    try career.acceptJob(club)
    career.staffOffice?.secureJob = true
    for season in 1...30 {
        while !career.seasonEnded {
            if (season == 1 || season == 30), career.week == 9 {
                precondition(career.market?.phase == .season)
                try encoder.encode(career).write(to: directory.appendingPathComponent("season-\(season)-week-9.json"))
            }
            try autoreleasepool { try career.advanceWeek() }
        }
        try career.openRetention()
        try career.openFreeAgency()
        for _ in 1...6 { try autoreleasepool { try career.resolveMarketRound() } }
        try career.beginDraft()
        if season == 1 || season == 30 {
            precondition(career.market?.phase == .draft && career.draft?.onClock?.owner == club)
            try encoder.encode(career).write(to: directory.appendingPathComponent("season-\(season).json"))
            print("Prepared season \(season), \(career.pickRights?.count ?? 0) pick rights")
        }
        if season == 30 { break }
        _ = try pickThroughDraft(&career)
        try career.finishPreseason()
        try career.completeCampRoster(for: club)
        try career.startNextSeason()
        print("Advanced to season \(season + 1) while generating the checkpoint.")
        fflush(stdout)
    }
} else if arguments.count == 5 && arguments[1] == "measure" {
    var career = try JSONDecoder().decode(Career.self, from: Data(contentsOf: URL(fileURLWithPath: arguments[2])))
    precondition(career.market?.phase == .draft)
    let turns = try pickThroughDraft(&career, observing: true)
    try encoder.encode(career).write(to: URL(fileURLWithPath: arguments[3]))
    let result = FinishedDraft(picks: career.draft!.selected.map(\.id), turns: turns)
    try encoder.encode(result).write(to: URL(fileURLWithPath: arguments[4]))
} else if arguments.count == 5 && arguments[1] == "measure-desk" {
    var career = try JSONDecoder().decode(Career.self, from: Data(contentsOf: URL(fileURLWithPath: arguments[2])))
    precondition(career.market?.phase == .season && career.week == 9)
    let owners = Dictionary(uniqueKeysWithValues: career.clubs.flatMap { club in
        club.players.map { ($0.id, club.id) }
    })
    let started = DispatchTime.now().uptimeNanoseconds
    autoreleasepool { career.runSellerDesk() }
    let elapsed = DispatchTime.now().uptimeNanoseconds - started
    let moved = career.clubs.reduce(0) { total, club in
        total + club.players.filter { owners[$0.id] != club.id }.count
    }
    try encoder.encode(career).write(to: URL(fileURLWithPath: arguments[3]))
    let result = SellerDeskTrial(elapsed: elapsed, playersMoved: moved)
    try encoder.encode(result).write(to: URL(fileURLWithPath: arguments[4]))
} else {
    fatalError("Expected prepare, measure, or measure-desk")
}
