import Darwin
import Foundation

let id = UUID(uuidString: "00000000-0000-4000-8000-000000000443")!

func folder(_ path: String) -> URL { URL(fileURLWithPath: path, isDirectory: true) }

struct Trial: Encodable {
    let age, rows, recordedRolls: Int
    let first: String
    let scoredSeconds, rollsSeconds: Double
}

func trial(directory: URL, age: Int, first: String) throws {
    let disk = CareerDisk(directory: directory)
    let opened = try autoreleasepool { try disk.resume(id) }
    precondition(opened.notice == nil && opened.career.history.count == age && opened.career.week == 1)
    let career = opened.career
    let baseline: [RetiredCareerLine]
    let review: [RetiredCareerLine]
    let scoredSeconds: Double
    let rollsSeconds: Double
    if first == "scored" {
        var started = ProcessInfo.processInfo.systemUptime
        baseline = autoreleasepool { career.scoredRetiredCareers(checkingCancellation: {}) }
        scoredSeconds = ProcessInfo.processInfo.systemUptime - started
        started = ProcessInfo.processInfo.systemUptime
        review = autoreleasepool { career.retiredCareers() }
        rollsSeconds = ProcessInfo.processInfo.systemUptime - started
    } else {
        var started = ProcessInfo.processInfo.systemUptime
        review = autoreleasepool { career.retiredCareers() }
        rollsSeconds = ProcessInfo.processInfo.systemUptime - started
        started = ProcessInfo.processInfo.systemUptime
        baseline = autoreleasepool { career.scoredRetiredCareers(checkingCancellation: {}) }
        scoredSeconds = ProcessInfo.processInfo.systemUptime - started
    }
    precondition(!baseline.isEmpty && baseline == review)
    let result = Trial(age: age, rows: baseline.count, recordedRolls: career.honorRolls?.count ?? 0,
                       first: first, scoredSeconds: scoredSeconds, rollsSeconds: rollsSeconds)
    print(String(decoding: try JSONEncoder().encode(result), as: UTF8.self))
}

let arguments = CommandLine.arguments
guard arguments.count >= 2 else { fatalError("Supply a benchmark command.") }
switch arguments[1] {
case "prepare":
    guard (arguments.count == 4 || arguments.count == 5), let targetAge = Int(arguments[3]) else {
        fatalError("Use prepare DIRECTORY TARGET_AGE [PREVIOUS_AGE]")
    }
    let previousAge: Int
    if arguments.count == 5 {
        guard let age = Int(arguments[4]), age > 0 else { fatalError("Invalid checkpoint age") }
        previousAge = age
    } else {
        previousAge = 0
    }
    guard targetAge > previousAge else { fatalError("The target must follow the checkpoint") }

    let root = folder(arguments[2])
    var career: Career
    let club: Int
    if previousAge > 0 {
        let previous = root.appendingPathComponent(String(previousAge), isDirectory: true)
        let resumed = try CareerDisk(directory: previous).resume(id)
        guard resumed.notice == nil, resumed.career.history.count >= previousAge, let savedClub = resumed.career.userClub else {
            fatalError("Could not resume the preceding checkpoint")
        }
        career = resumed.career
        club = savedClub
    } else {
        career = Career(seed: 64511, id: id)
        club = career.openings[1]
        try career.acceptJob(club)
        career.staffOffice?.secureJob = true
    }
    for age in (previousAge + 1)...targetAge {
        let started = ProcessInfo.processInfo.systemUptime
        while !career.seasonEnded { try autoreleasepool { try career.advanceWeek() } }
        try career.openRetention()
        try career.openFreeAgency()
        for _ in 1...6 { try autoreleasepool { try career.resolveMarketRound() } }
        try career.beginDraft()
        while career.market?.phase == .draft {
            guard let choice = career.draft?.board.filter({ $0.teamID == nil }).min(by: {
                ($0.publicRank ?? Int.max, $0.id) < ($1.publicRank ?? Int.max, $1.id)
            }) else { fatalError("No prospect on the board") }
            try autoreleasepool { try career.chooseProspect(choice.id) }
        }
        try career.completeCampRoster(for: club)
        try career.startNextSeason()
        print("Generated season \(age) in \(ProcessInfo.processInfo.systemUptime - started) seconds.")
        fflush(stdout)
    }

    let checkpoint = root.appendingPathComponent(String(targetAge), isDirectory: true)
    let disk = CareerDisk(directory: checkpoint)
    try autoreleasepool {
        try disk.save(career)
        let restored = try disk.resume(id)
        guard restored.notice == nil, restored.career == career else {
            fatalError("The saved checkpoint changed the generated career")
        }
    }
    print("Verified season \(targetAge) checkpoint.")


case "measure":
    guard arguments.count == 5, let age = Int(arguments[3]), ["scored", "rolls"].contains(arguments[4])
    else { fatalError("Use measure DIRECTORY AGE scored|rolls.") }
    try trial(directory: folder(arguments[2]), age: age, first: arguments[4])
default:
    fatalError("Use prepare or measure.")
}
