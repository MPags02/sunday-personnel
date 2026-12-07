import Foundation

let benchmarkID = UUID(uuidString: "00000000-0000-4000-8000-000000000445")!

struct Timing: Codable {
    let year, freeAgents: Int
    let userCutdown, openingDay: Double
}

func elapsed(_ step: () throws -> Void) rethrows -> Double {
    let start = DispatchTime.now().uptimeNanoseconds
    try autoreleasepool { try step() }
    return Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000_000
}

func reachOpeningCamp(_ game: inout Career) throws {
    precondition(game.seasonEnded && game.market?.phase == .review)
    try game.openRetention()
    try game.openFreeAgency()
    for _ in 1...6 { try autoreleasepool { try game.resolveMarketRound() } }
    try game.beginDraft()
    while game.market?.phase == .draft {
        guard let choice = game.draft?.board.lazy.filter({ $0.teamID == nil }).min(by: {
            ($0.publicRank ?? Int.max, $0.id) < ($1.publicRank ?? Int.max, $1.id)
        }) else { preconditionFailure("No prospect available on the board") }
        let cursor = game.draft?.cursor
        try autoreleasepool { try game.chooseProspect(choice.id) }
        precondition(game.market?.phase != .draft || game.draft?.cursor != cursor)
    }
    try game.finishPreseason()
}

func prepare(_ directory: URL) throws {
    var game = Career(seed: 64511, id: benchmarkID)
    let club = game.openings[1]
    try game.acceptJob(club)
    game.staffOffice?.secureJob = true
    for age in 1...30 {
        while !game.seasonEnded { try autoreleasepool { try game.advanceWeek() } }
        try reachOpeningCamp(&game)
        if age == 1 || age == 30 {
            let location = directory.appendingPathComponent("age-\(age)", isDirectory: true)
            try autoreleasepool { try CareerDisk(directory: location).save(game) }
            print("Prepared the camp checkpoint at season \(age)")
        }
        if age == 30 { break }
        try game.completeCampRoster(for: club)
        try game.startNextSeason()
    }
}

let args = CommandLine.arguments
if args.count == 3 && args[1] == "prepare" {
    try prepare(URL(fileURLWithPath: args[2], isDirectory: true))
} else if args.count == 5 && args[1] == "measure" {
    let directory = URL(fileURLWithPath: args[2], isDirectory: true)
    let opened = try CareerDisk(directory: directory).resume(benchmarkID)
    var game = opened.career
    precondition(opened.notice == nil && game.market?.phase == .camp)
    let club = game.userClub!
    let year = game.year
    let freeAgents = game.market?.freeAgents.count ?? 0
    let userCutdown = try elapsed { try game.completeCampRoster(for: club) }
    let openingDay = try elapsed { try game.startNextSeason() }
    precondition(game.year == year + 1 && game.week == 1 && game.market?.phase == .season)
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    try encoder.encode(game).write(to: URL(fileURLWithPath: args[3]))
    try encoder.encode(Timing(year: year, freeAgents: freeAgents, userCutdown: userCutdown,
                              openingDay: openingDay)).write(to: URL(fileURLWithPath: args[4]))
} else {
    fatalError("Use prepare DIRECTORY or measure CHECKPOINT RESULT TIMING")
}
