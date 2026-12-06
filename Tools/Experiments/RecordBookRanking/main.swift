import Foundation

let arguments = CommandLine.arguments
let id = UUID(uuidString: "00000000-0000-4000-8000-000000000444")!

func folder(_ path: String) -> URL { URL(fileURLWithPath: path, isDirectory: true) }

struct Result: Encodable {
    let span, category: String
    let club: Int?
    let leaders: [Row]
}

struct Row: Encodable {
    let id, name: String
    let position: String?
    let value: Double
}

func rows(_ leaders: [RecordEntry]) -> [Row] {
    leaders.map { Row(id: $0.id, name: $0.name, position: $0.position?.rawValue, value: $0.value) }
}

func inspect(_ career: Career, categories: [RecordCategory], resultPath: String, shared: Bool) throws {
    var results: [Result] = []
    var seconds: [String: Double] = [:]
    for club in [nil, career.userClub ?? 0] {
        let scope = club == nil ? "league" : "club"
        var seasonRows: [RecordSpan: CategorizedRecords]?
        var gameRows: CategorizedRecords?
        for span in RecordSpan.allCases {
            let start = ProcessInfo.processInfo.systemUptime
            for (index, category) in categories.enumerated() {
                let leaders: [RecordEntry]
                if !shared {
                    leaders = autoreleasepool { career.recordBook(category, span: span, club: club) }
                } else if span == .game {
                    if gameRows == nil {
                        gameRows = autoreleasepool { career.categorizedGameRecords(club: club, checkingCancellation: {}) }
                    }
                    leaders = gameRows?[category] ?? []
                } else {
                    if seasonRows == nil {
                        seasonRows = autoreleasepool { career.seasonAndCareerRecords(club: club, checkingCancellation: {}) }
                    }
                    leaders = seasonRows?[span]?[category] ?? []
                }
                if index == 0 {
                    seconds["\(scope) \(span.rawValue) first result"] = ProcessInfo.processInfo.systemUptime - start
                }
                results.append(Result(span: span.rawValue, category: category.rawValue, club: club,
                    leaders: rows(leaders)))
            }
            seconds["\(scope) \(span.rawValue) categories"] = ProcessInfo.processInfo.systemUptime - start
        }
    }
    precondition(results.count == RecordSpan.allCases.count * categories.count * 2)
    precondition(RecordSpan.allCases.allSatisfy { span in
        results.contains { $0.span == span.rawValue && !$0.leaders.isEmpty }
    })
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    try encoder.encode(results).write(to: URL(fileURLWithPath: resultPath))
    FileHandle.standardOutput.write(try encoder.encode(seconds))
    FileHandle.standardOutput.write(Data([10]))
}

guard arguments.count >= 2 else { fatalError("Supply a benchmark command") }
switch arguments[1] {
case "legacy":
    precondition(arguments.count == 6 && ["single", "shared"].contains(arguments[5]))
    let fixture = URL(fileURLWithPath: arguments[2])
    let data = try (Data(contentsOf: fixture) as NSData).decompressed(using: .lzma) as Data
    let disk = CareerDisk(directory: folder(arguments[3]))
    let career = try disk.install(disk.previewImport(data))
    try inspect(career, categories: RecordCategory.allCases, resultPath: arguments[4], shared: arguments[5] == "shared")

case "packed":
    precondition(arguments.count == 5 && ["single", "shared"].contains(arguments[4]))
    let disk = CareerDisk(directory: folder(arguments[2]))
    let loaded = try autoreleasepool { try disk.resume(id) }
    precondition(loaded.notice == nil && loaded.career.history.count >= 30)
    precondition(!loaded.career.historyArchive.filed.isEmpty)
    try inspect(loaded.career, categories: [.passYards, .receivingYards, .tackles], resultPath: arguments[3], shared: arguments[4] == "shared")

case "first":
    precondition(arguments.count == 5 && ["league", "club"].contains(arguments[4]))
    let disk = CareerDisk(directory: folder(arguments[2]))
    let loaded = try autoreleasepool { try disk.resume(id) }
    let career = loaded.career
    let playedSeasons = career.history.filter { $0.beforeFirstAppointment != true }.count
    precondition(loaded.notice == nil && playedSeasons == 30 && !career.historyArchive.filed.isEmpty)
    let club: Int? = arguments[4] == "club" ? career.userClub : nil
    precondition(arguments[4] != "club" || club != nil)
    let started = ProcessInfo.processInfo.systemUptime
    let records = autoreleasepool { career.seasonAndCareerRecords(club: club, checkingCancellation: {}) }
    let elapsed = ProcessInfo.processInfo.systemUptime - started
    let results = [RecordSpan.season, .career].flatMap { span in
        RecordCategory.allCases.map { category in
            Result(span: span.rawValue, category: category.rawValue, club: club,
                   leaders: rows(records[span]?[category] ?? []))
        }
    }
    precondition(results.count == 26 && results.contains { !$0.leaders.isEmpty })
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    try encoder.encode(results).write(to: URL(fileURLWithPath: arguments[3]))
    print(elapsed, career.historyArchive.filed.count)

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

default:
    fatalError("Unknown benchmark command")
}
