import Foundation

let careerID = UUID(uuidString: "00000000-0000-4000-8000-000000000445")!
let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys]

func folder(_ path: String) -> URL {
    URL(fileURLWithPath: path, isDirectory: true)
}

func checkpoint(_ career: Career, in root: URL, phase: String, age: Int) throws {
    let directory = root.appendingPathComponent(String(age), isDirectory: true)
        .appendingPathComponent(phase, isDirectory: true)
    let disk = CareerDisk(directory: directory)
    try disk.save(career)
    let reopened = try disk.resume(careerID)
    guard reopened.notice == nil, reopened.career == career else {
        fatalError("The season \(age) \(phase) checkpoint did not round-trip.")
    }
    let game = reopened.career
    let files = game.historyArchive.filed
    let eligible = (game.market?.freeAgents ?? []).filter { $0.weeksOut == 0 }
    let filedFreeAgents = eligible.filter { files[$0.id] != nil }.count
    guard !eligible.isEmpty, age < 30 || !files.isEmpty else {
        fatalError("Expected eligible free agents and filed histories in the season-30 sample.")
    }
    print("Season \(age) \(phase) Week \(game.week), \(game.lostStarterReviews.count) injury review clubs, "
          + "\(eligible.count) eligible free agents, \(files.count) filed histories, "
          + "\(filedFreeAgents) eligible free agents with a filed history.")
    fflush(stdout)
}

func prepare(_ root: URL, through finalAge: Int) throws {
    var career = Career(seed: 64511, id: careerID)
    let club = career.openings[1]
    try career.acceptJob(club)
    career.staffOffice?.secureJob = true

    for age in 1...finalAge {
        var scheduledSaved = false
        var injurySaved = false
        let verifyAge = age == finalAge
        while !career.seasonEnded {
            if verifyAge, !scheduledSaved, career.week == 5 {
                precondition(career.scheduledUpgradeReview)
                try autoreleasepool { try checkpoint(career, in: root, phase: "scheduled", age: age) }
                scheduledSaved = true
            }
            if verifyAge, !injurySaved, (8...18).contains(career.week),
               !career.scheduledUpgradeReview, !career.lostStarterReviews.isEmpty {
                try autoreleasepool { try checkpoint(career, in: root, phase: "week", age: age) }
                injurySaved = true
            }
            if age == finalAge && scheduledSaved && injurySaved { return }
            try autoreleasepool { try career.advanceWeek() }
        }
        guard !verifyAge || (scheduledSaved && injurySaved) else {
            fatalError("Season \(age) did not supply both checks.")
        }
        try career.openRetention()
        try career.openFreeAgency()
        for _ in 1...6 { try autoreleasepool { try career.resolveMarketRound() } }
        try career.beginDraft()
        while career.market?.phase == .draft {
            guard let choice = career.draft?.board.filter({ $0.teamID == nil }).min(by: {
                ($0.publicRank ?? Int.max, $0.id) < ($1.publicRank ?? Int.max, $1.id)
            }) else { fatalError("No prospect on the board.") }
            try autoreleasepool { try career.chooseProspect(choice.id) }
        }
        try career.finishPreseason()
        try career.completeCampRoster(for: club)
        try career.startNextSeason()
        print("Generated season \(age).")
        fflush(stdout)
    }
}

func measure(phase: String, source: URL, result: URL, timing: URL) throws {
    let opened = try CareerDisk(directory: source).resume(careerID)
    guard opened.notice == nil else { fatalError("The benchmark loaded a backup.") }
    var game = opened.career
    let openingWeek = game.week
    precondition(!game.seasonEnded && game.scheduledUpgradeReview == (phase == "scheduled"))
    precondition(phase == "scheduled" ? openingWeek == 5 :
        (8...18).contains(openingWeek) && !game.lostStarterReviews.isEmpty)

    let start = DispatchTime.now().uptimeNanoseconds
    try autoreleasepool { try game.advanceWeek() }
    let seconds = Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000_000
    precondition(seconds.isFinite && seconds > 0 && game.week == openingWeek + 1)
    try encoder.encode([seconds]).write(to: timing)
    try encoder.encode(game).write(to: result)
}

let args = CommandLine.arguments
if args.count == 4, args[1] == "prepare", let age = Int(args[3]), age > 0 {
    try prepare(folder(args[2]), through: age)
} else if args.count == 6, args[1] == "measure", ["scheduled", "week"].contains(args[2]) {
    try measure(phase: args[2], source: folder(args[3]), result: URL(fileURLWithPath: args[4]),
                timing: URL(fileURLWithPath: args[5]))
} else {
    fatalError("Use prepare DIRECTORY AGE or measure PHASE DIRECTORY RESULT TIMING.")
}
