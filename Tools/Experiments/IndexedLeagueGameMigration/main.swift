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
        try advanceOneSeason(&career, club: club)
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

case "compare":
    guard arguments.count == 6, let age = Int(arguments[4]), [1, 30].contains(age) else {
        fatalError("Use compare SOURCE_CAREER DIRECTORY AGE control|candidate")
    }
    try compareSave(source: URL(fileURLWithPath: arguments[2]), directory: folder(arguments[3]), age: age, arm: arguments[5])
case "transition":
    guard arguments.count == 5, let age = Int(arguments[3]), (31...34).contains(age),
          ["control", "candidate"].contains(arguments[4]) else {
        fatalError("Use transition DIRECTORY AGE control|candidate")
    }
    try measureTransition(directory: folder(arguments[2]), age: age, arm: arguments[4])
case "verify-transition":
    guard arguments.count == 5, let age = Int(arguments[4]), (31...34).contains(age) else {
        fatalError("Use verify-transition CONTROL_DIRECTORY CANDIDATE_DIRECTORY AGE")
    }
    try verifyTransition(control: folder(arguments[2]), candidate: folder(arguments[3]), age: age)
default:
    fatalError("Unknown archive audit command")
}

private struct MigrationSample: Encodable {
    let arm: String
    let age, sourceVersion, savedVersion, sourceBytes, savedBytes, sourceVaultBytes, savedVaultBytes, gamesInSampledSeason: Int
    let indexedSeasons, rebuiltBytes: Int
    let rebuildSeconds: Double
    let legacyOpenSeconds, firstSaveSeconds, reopenedSeconds, selectedSeasonSeconds, cachedSaveSeconds: Double
}

private func readEnvelope(_ bytes: Data) throws -> (version: Int, vault: Data) {
    let plist = try PropertyListSerialization.propertyList(from: bytes, format: nil)
    guard let envelope = plist as? [String: Any], let version = envelope["version"] as? Int,
          let dynasty = envelope["dynasty"] as? [String: Any], let vault = dynasty["vault"] as? Data else {
        fatalError("Expected a career with a saved season vault")
    }
    return (version, vault)
}

private func compareSave(source: URL, directory: URL, age: Int, arm: String) throws {
    precondition(arm == "control" || arm == "candidate")
    let clock = ProcessInfo.processInfo
    let manager = FileManager.default
    try manager.createDirectory(at: directory, withIntermediateDirectories: true)
    let base = directory.appendingPathComponent(id.uuidString)
    let primary = base.appendingPathExtension("career")
    let backup = base.appendingPathExtension("backup")
    try manager.copyItem(at: source, to: primary)
    let before = CareerDisk(directory: directory)
    var started = clock.systemUptime
    let opened = try autoreleasepool { try before.resume(id) }
    let legacyOpen = clock.systemUptime - started
    precondition(opened.notice == nil && opened.career.week == 1)
    precondition(opened.career.history.filter { $0.beforeFirstAppointment != true }.count == age)

    started = clock.systemUptime
    try autoreleasepool { try before.save(opened.career) }
    let firstSave = clock.systemUptime - started
    before.closeSession()

    let after = CareerDisk(directory: directory)
    started = clock.systemUptime
    let reopened = try autoreleasepool { try after.resume(id) }
    let reopen = clock.systemUptime - started
    precondition(reopened.notice == nil)

    guard let oldest = reopened.career.leagueGameSeasons?.keys.min(),
          let archived = reopened.career.leagueGameSeasons?[oldest] else {
        fatalError("No completed league game log was saved")
    }
    started = clock.systemUptime
    let games = autoreleasepool { archived.read() }
    let selectedSeason = clock.systemUptime - started
    guard let games, games.count == archived.count, let original = opened.career.leagueGameSeasons?[oldest] else {
        fatalError("Could not read the selected archived season")
    }

    let originalData = try Data(contentsOf: source)
    let savedData = try Data(contentsOf: primary)
    let originalEnvelope = try readEnvelope(originalData)
    let savedEnvelope = try readEnvelope(savedData)
    let previous = try Data(contentsOf: backup)
    precondition(previous == originalData)
    precondition(reopened.career == opened.career)
    precondition(original.read() == games)
    precondition(originalEnvelope.version < 9)
    precondition(savedEnvelope.version == originalEnvelope.version && savedEnvelope.vault == originalEnvelope.vault)

    started = clock.systemUptime
    try autoreleasepool { try after.save(reopened.career) }
    let cachedSave = clock.systemUptime - started
    let cachedData = try Data(contentsOf: primary)
    let cachedEnvelope = try readEnvelope(cachedData)
    let warmBackup = try Data(contentsOf: backup)
    precondition(cachedEnvelope.vault == savedEnvelope.vault && warmBackup == savedData)
    var edited = reopened.career
    guard let filmIndex = edited.filmArchive?.firstIndex(where: { $0.year < edited.year }) else {
        fatalError("The archived fixture needs completed film")
    }
    edited.filmArchive?[filmIndex].reviewNote = "Changed an old game to rebuild the vault."
    started = clock.systemUptime
    try autoreleasepool { try after.save(edited) }
    let rebuildSeconds = clock.systemUptime - started
    let rebuiltData = try Data(contentsOf: primary)
    let rebuilt = try readEnvelope(rebuiltData)
    let backupData = try Data(contentsOf: backup)
    precondition(backupData == cachedData)
    let envelope = try PropertyListSerialization.propertyList(from: rebuiltData, format: nil) as? [String: Any]
    let dynasty = envelope?["dynasty"] as? [String: Any]
    let archive = try CareerArchivePage(rebuilt.vault, expandedSize: dynasty?["expandedVault"] as? Int).read()
    let fields = try PropertyListSerialization.propertyList(from: archive, format: nil) as? [String: Any]
    let pages = fields?["leagueGames"] as? [String: [String: Any]] ?? [:]
    let indexed = pages.values.filter { $0["indexedChecksum"] != nil }.count
    precondition(arm == "candidate" ? rebuilt.version == 9 && indexed == min(age, 2) : rebuilt.version < 9 && indexed == 0)
    let restored = try autoreleasepool { try CareerDisk(directory: directory).resume(id) }
    precondition(restored.notice == nil && restored.career == edited)

    let sample = MigrationSample(arm: arm, age: age, sourceVersion: originalEnvelope.version, savedVersion: savedEnvelope.version,
                                 sourceBytes: originalData.count, savedBytes: savedData.count,
                                 sourceVaultBytes: originalEnvelope.vault.count, savedVaultBytes: savedEnvelope.vault.count,
                                 gamesInSampledSeason: games.count, indexedSeasons: indexed, rebuiltBytes: rebuiltData.count,
                                 rebuildSeconds: rebuildSeconds, legacyOpenSeconds: legacyOpen, firstSaveSeconds: firstSave,
                                 reopenedSeconds: reopen, selectedSeasonSeconds: selectedSeason, cachedSaveSeconds: cachedSave)
    let encoder = JSONEncoder()
    encoder.outputFormatting = .sortedKeys
    print(String(decoding: try encoder.encode(sample), as: UTF8.self))
}

private func advanceOneSeason(_ career: inout Career, club: Int) throws {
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
}

private struct TransitionSample: Encodable {
    let arm: String
    let age, calendarYear, sourceVersion, savedVersion, sourceBytes, rolloverSaveBytes, rolloverVaultBytes, weekTwoSaveBytes: Int
    let rolloverSaveSeconds, weekTwoSaveSeconds: Double
    let archivedGames: Int
    let previousIndexedYears, indexedYears, newlyIndexedYears: [Int]
}

private func indexedPageBytes(in data: Data, vault: Data) throws -> (years: [Int], indexed: [Int: Data]) {
    guard let envelope = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
          let dynasty = envelope["dynasty"] as? [String: Any] else { fatalError("Missing saved career archive") }
    let archive = try CareerArchivePage(vault, expandedSize: dynasty["expandedVault"] as? Int).read()
    guard let fields = try PropertyListSerialization.propertyList(from: archive, format: nil) as? [String: Any],
          let pages = fields["leagueGames"] as? [String: [String: Any]] else { fatalError("Missing historical game pages") }
    var indexed: [Int: Data] = [:]
    var years: [Int] = []
    for (key, page) in pages {
        guard let year = Int(key), page["count"] as? Int == 272, let payload = page["data"] as? Data
        else { fatalError("Incomplete stored season page \(key)") }
        years.append(year)
        if page["indexedChecksum"] != nil { indexed[year] = payload }
    }
    return (years.sorted(), indexed)
}

private func playedSeasons(in career: Career) -> Int {
    career.history.filter { $0.beforeFirstAppointment != true }.count
}

private func measureTransition(directory: URL, age: Int, arm: String) throws {
    let clock = ProcessInfo.processInfo
    let file = directory.appendingPathComponent(id.uuidString)
    let primary = file.appendingPathExtension("career")
    let backup = file.appendingPathExtension("backup")
    let before = try Data(contentsOf: primary)
    let beforeEnvelope = try readEnvelope(before)
    let prior = try indexedPageBytes(in: before, vault: beforeEnvelope.vault)
    let disk = CareerDisk(directory: directory)
    let opened = try autoreleasepool { try disk.resume(id) }
    precondition(opened.notice == nil && playedSeasons(in: opened.career) == age - 1)
    var career = opened.career
    let previousYear = career.year
    guard let club = career.userClub else { fatalError("Missing user club") }
    try advanceOneSeason(&career, club: club)
    precondition(career.week == 1 && playedSeasons(in: career) == age && career.year == previousYear + 1)

    var started = clock.systemUptime
    try autoreleasepool { try disk.save(career) }
    let rolloverSeconds = clock.systemUptime - started
    let rollover = try Data(contentsOf: primary)
    let rolloverEnvelope = try readEnvelope(rollover)
    let rolloverBackup = try Data(contentsOf: backup)
    precondition(rolloverBackup == before, "Rollover must preserve the exact prior save as backup")
    let converted = try indexedPageBytes(in: rollover, vault: rolloverEnvelope.vault)
    precondition(converted.years == (prior.years + [previousYear]).sorted(), "Rollover omitted an existing or completed season")
    precondition(prior.indexed.allSatisfy { converted.indexed[$0.key] == $0.value },
                 "Rollover changed bytes of a previously indexed season")
    let newYears = converted.indexed.keys.filter { prior.indexed[$0] == nil }.sorted()
    if arm == "candidate" {
        precondition((1...2).contains(newYears.count) && rolloverEnvelope.version == 9,
                     "Expected an ordinary bounded V9 rollover")
    } else {
        precondition(converted.indexed.isEmpty && rolloverEnvelope.version == 8)
    }

    // Reload the rebuilt archive in a fresh session, then advance using the real weekly engine.
    disk.closeSession()
    let resumed = try autoreleasepool { try disk.resume(id) }
    precondition(resumed.notice == nil && resumed.career == career)
    career = resumed.career
    try autoreleasepool { try career.advanceWeek() }
    precondition(career.week == 2)
    started = clock.systemUptime
    try autoreleasepool { try disk.save(career) }
    let weekTwoSeconds = clock.systemUptime - started
    let weekTwo = try Data(contentsOf: primary)
    let weekTwoEnvelope = try readEnvelope(weekTwo)
    let weekTwoBackup = try Data(contentsOf: backup)
    precondition(weekTwoEnvelope.version == rolloverEnvelope.version && weekTwoEnvelope.vault == rolloverEnvelope.vault,
                 "A normal weekly autosave must reuse the last season vault byte for byte")
    precondition(weekTwoBackup == rollover)
    let reopened = try autoreleasepool { try CareerDisk(directory: directory).resume(id) }
    precondition(reopened.notice == nil && reopened.career == career)

    let measurement = TransitionSample(
        arm: arm, age: age, calendarYear: career.year, sourceVersion: beforeEnvelope.version,
        savedVersion: weekTwoEnvelope.version, sourceBytes: before.count,
        rolloverSaveBytes: rollover.count, rolloverVaultBytes: rolloverEnvelope.vault.count,
        weekTwoSaveBytes: weekTwo.count, rolloverSaveSeconds: rolloverSeconds, weekTwoSaveSeconds: weekTwoSeconds,
        archivedGames: converted.years.count * 272, previousIndexedYears: prior.indexed.keys.sorted(),
        indexedYears: converted.indexed.keys.sorted(), newlyIndexedYears: newYears)
    let encoder = JSONEncoder()
    encoder.outputFormatting = .sortedKeys
    print(String(decoding: try encoder.encode(measurement), as: UTF8.self))
}

private func verifyTransition(control: URL, candidate: URL, age: Int) throws {
    let old = try autoreleasepool { try CareerDisk(directory: control).resume(id) }
    let current = try autoreleasepool { try CareerDisk(directory: candidate).resume(id) }
    precondition(old.notice == nil && current.notice == nil && old.career.week == 2 && current.career.week == 2)
    precondition(playedSeasons(in: old.career) == age && playedSeasons(in: current.career) == age)
    precondition(old.career == current.career, "Released and deferred writers produced different careers")
    guard let left = old.career.leagueGameSeasons, let right = current.career.leagueGameSeasons else {
        fatalError("Missing current and legacy league log")
    }
    precondition(left.keys == right.keys, "Archive season coverage differs between careers")
    for year in left.keys.sorted() {
        try autoreleasepool {
            guard let oldGames = left[year]?.read(), let newGames = right[year]?.read() else {
                throw CocoaError(.fileReadCorruptFile)
            }
            precondition(oldGames.count == 272 && oldGames == newGames, "Historical games differ in \(year)")
        }
    }
    print("Verified both full careers and every archived game at age \(age).")
}
