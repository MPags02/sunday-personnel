import Foundation

let arguments = CommandLine.arguments
let id = UUID(uuidString: "00000000-0000-4000-8000-000000000444")!

func folder(_ path: String) -> URL { URL(fileURLWithPath: path, isDirectory: true) }

guard arguments.count >= 2 else { fatalError("Supply an archive audit command") }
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

case "measure-native":
    guard arguments.count == 5, let age = Int(arguments[3]), [1, 30].contains(age),
          let writer = RetiredHistoryWriter(rawValue: arguments[4]) else {
        fatalError("Use measure-native CHECKPOINT_DIRECTORY AGE frequency|single-pass")
    }
    let file = folder(arguments[2]).appendingPathComponent(id.uuidString).appendingPathExtension("career")
    try measureNativeRetiredHistory(file, age: age, writer: writer)

case "check-compact-codec":
    try verifyCompactValues(writer: .frequency)
    try verifyCompactValues(writer: .singlePass)

case "measure-bounded":
    guard arguments.count == 5, let age = Int(arguments[3]), [1, 30].contains(age),
          ["old-first", "old-last"].contains(arguments[4]) else {
        fatalError("Use measure-bounded CHECKPOINT_DIRECTORY AGE old-first|old-last")
    }
    let file = folder(arguments[2]).appendingPathComponent(id.uuidString).appendingPathExtension("career")
    try measureBoundedRetiredHistory(file, age: age, oldFirst: arguments[4] == "old-first")

case "check-bounded-retired":
    try verifyBoundedRetiredHistory()

case "verify-retired":
    guard arguments.count == 4 else {
        fatalError("Use verify-retired CHECKPOINT_DIRECTORY RESTORED_HISTORY")
    }
    let file = folder(arguments[2]).appendingPathComponent(id.uuidString).appendingPathExtension("career")
    let checkpoint = try Data(contentsOf: file)
    guard let envelope = try PropertyListSerialization.propertyList(from: checkpoint, format: nil) as? [String: Any],
          let dynasty = envelope["dynasty"] as? [String: Any],
          let page = dynasty["retiredHistory"] as? [String: Any],
          let payload = page["payload"] as? Data else {
        fatalError("Expected a released checkpoint with filed retirees")
    }
    let original = try CareerArchivePage(payload, expandedSize: page["expandedSize"] as? Int).read()
    let recovered = try Data(contentsOf: URL(fileURLWithPath: arguments[3]))
    let decoder = PropertyListDecoder()
    let current = try decoder.decode([Int: FiledPlayerSeasons].self, from: original)
    let indexed = try decoder.decode([Int: FiledPlayerSeasons].self, from: recovered)
    precondition(Set(current.keys) == Set(indexed.keys) && !current.isEmpty)
    var seasons = 0
    for (id, legacy) in current {
        guard let compact = indexed[id], let old = legacy.read(), let new = compact.read(),
              legacy.firstYear == compact.firstYear, legacy.lastYear == compact.lastYear,
              legacy.lastName == compact.lastName, legacy.lastNamedPosition == compact.lastNamedPosition,
              old == new else {
            fatalError("The retired history for \(id) changed")
        }
        seasons += old.count
    }
    print("Swift verified \(current.count) filed players and \(seasons) season rows.")
default:
    fatalError("Unknown archive audit command")
}
