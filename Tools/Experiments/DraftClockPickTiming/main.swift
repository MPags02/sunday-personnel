import Foundation

func elapsed(_ action: () throws -> Void) rethrows -> Double {
    let start = DispatchTime.now().uptimeNanoseconds
    try action()
    return Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000_000
}

func pickThroughDraft(_ career: inout Career) throws -> [Double] {
    var times: [Double] = []
    while career.market?.phase == .draft {
        guard let board = career.draft, let choice = board.board.lazy.filter({ $0.teamID == nil }).min(by: {
            ($0.publicRank ?? Int.max, $0.id) < ($1.publicRank ?? Int.max, $1.id)
        }) else { preconditionFailure("No player available on the draft board") }
        times.append(try elapsed { try autoreleasepool { try career.chooseProspect(choice.id) } })
        precondition(career.market?.phase != .draft || career.draft?.cursor != board.cursor)
    }
    precondition(career.market?.phase == .camp && !times.isEmpty)
    return times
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
        while !career.seasonEnded { try autoreleasepool { try career.advanceWeek() } }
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
    }
} else if arguments.count == 6 && arguments[1] == "measure" {
    var career = try JSONDecoder().decode(Career.self, from: Data(contentsOf: URL(fileURLWithPath: arguments[2])))
    precondition(career.market?.phase == .draft)
    let picks = try pickThroughDraft(&career)
    try encoder.encode(career).write(to: URL(fileURLWithPath: arguments[3]))

    // Give every club the same veteran pool as the full draft, without taking any picks.
    let checkpoint = try JSONDecoder().decode(Career.self, from: Data(contentsOf: URL(fileURLWithPath: arguments[2])))
    var firstAlternatives: [Int: [Position: Int]]?
    let scans = (1...8).map { _ in
        var clock = DraftClockMarket(game: checkpoint)
        var alternatives: [Int: [Position: Int]] = [:]
        let seconds = elapsed {
            alternatives = Dictionary(uniqueKeysWithValues: checkpoint.clubs.map { club in
                (club.id, clock.veteranAlternatives(for: club, game: checkpoint))
            })
        }
        if let firstAlternatives {
            precondition(alternatives == firstAlternatives, "A repeated veteran scan changed the alternatives")
        } else {
            firstAlternatives = alternatives
        }
        return seconds
    }
    guard let firstAlternatives else { preconditionFailure("No veteran scans finished") }
    let quotes = firstAlternatives.mapValues { byPosition in
        Dictionary(uniqueKeysWithValues: byPosition.map { ($0.key.rawValue, $0.value) })
    }
    try encoder.encode(quotes).write(to: URL(fileURLWithPath: arguments[4]))
    struct Timing: Encodable {
        let gmPicks, veteranScans: [Double]
    }
    try encoder.encode(Timing(gmPicks: picks, veteranScans: scans)).write(to: URL(fileURLWithPath: arguments[5]))
} else {
    fatalError("Expected prepare or measure")
}
