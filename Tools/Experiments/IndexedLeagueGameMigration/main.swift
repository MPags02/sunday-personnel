import CryptoKit
import Darwin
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

case "compare":
    guard arguments.count == 6, let age = Int(arguments[4]), [1, 30].contains(age) else {
        fatalError("Use compare SOURCE_CAREER DIRECTORY AGE serial|parallel")
    }
    try compareSave(source: URL(fileURLWithPath: arguments[2]), directory: folder(arguments[3]), age: age, arm: arguments[5])
default:
    fatalError("Unknown archive audit command")
}

private struct MigrationSample: Encodable {
    let arm: String
    let age, sourceVersion, savedVersion, sourceBytes, savedBytes, sourceVaultBytes, savedVaultBytes, gamesInSampledSeason: Int
    let legacyOpenSeconds, firstSaveSeconds, reopenedSeconds, selectedSeasonSeconds, cachedSaveSeconds: Double
    let openPeakRSSBytes, firstSavePeakRSSBytes: Int64
    let pageDigests: [Int: String]
}

private func peakRSSBytes() -> Int64 {
    // Darwin reports ru_maxrss in bytes. Read it before the later equality checks allocate.
    var usage = rusage()
    precondition(getrusage(RUSAGE_SELF, &usage) == 0)
    return Int64(usage.ru_maxrss)
}

private func digestGamePages(_ pages: [Int: ArchivedLeagueGames]) throws -> [Int: String] {
    struct WirePage: Decodable {
        let data: Data
        let indexedChecksum: UInt64?
    }

    let encoder = PropertyListEncoder()
    encoder.outputFormat = .binary
    let decoder = PropertyListDecoder()
    return try pages.mapValues { page in
        let wire = try decoder.decode(WirePage.self, from: encoder.encode(page))
        precondition(wire.indexedChecksum != nil)
        return SHA256.hash(data: wire.data).map { String(format: "%02x", $0) }.joined()
    }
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
    precondition(arm == "serial" || arm == "parallel")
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
    let openPeakRSS = peakRSSBytes()
    precondition(opened.notice == nil && opened.career.week == 1)
    precondition(opened.career.history.filter { $0.beforeFirstAppointment != true }.count == age)

    started = clock.systemUptime
    try autoreleasepool { try before.save(opened.career) }
    let firstSave = clock.systemUptime - started
    let firstSavePeakRSS = peakRSSBytes()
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
    precondition(savedEnvelope.version == 9)
    let completed = reopened.career.leagueGameSeasons ?? [:]
    precondition(completed.count == age)
    let pageDigests = try digestGamePages(completed)

    started = clock.systemUptime
    try autoreleasepool { try after.save(reopened.career) }
    let cachedSave = clock.systemUptime - started
    let cachedData = try Data(contentsOf: primary)
    let cachedEnvelope = try readEnvelope(cachedData)
    let warmBackup = try Data(contentsOf: backup)
    precondition(cachedEnvelope.vault == savedEnvelope.vault && warmBackup == savedData)
    let sample = MigrationSample(arm: arm, age: age, sourceVersion: originalEnvelope.version, savedVersion: savedEnvelope.version,
                                 sourceBytes: originalData.count, savedBytes: savedData.count,
                                 sourceVaultBytes: originalEnvelope.vault.count, savedVaultBytes: savedEnvelope.vault.count,
                                 gamesInSampledSeason: games.count, legacyOpenSeconds: legacyOpen, firstSaveSeconds: firstSave,
                                 reopenedSeconds: reopen, selectedSeasonSeconds: selectedSeason, cachedSaveSeconds: cachedSave,
                                 openPeakRSSBytes: openPeakRSS, firstSavePeakRSSBytes: firstSavePeakRSS, pageDigests: pageDigests)
    let encoder = JSONEncoder()
    encoder.outputFormatting = .sortedKeys
    print(String(decoding: try encoder.encode(sample), as: UTF8.self))
}
