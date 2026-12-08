import CryptoKit
import Darwin
import Foundation

let arguments = CommandLine.arguments
let id = UUID(uuidString: "00000000-0000-4000-8000-000000000444")!

func folder(_ path: String) -> URL { URL(fileURLWithPath: path, isDirectory: true) }

func timed<T>(_ work: () throws -> T) rethrows -> (T, Double) {
    let start = ProcessInfo.processInfo.systemUptime
    let result = try work()
    return (result, ProcessInfo.processInfo.systemUptime - start)
}

func footprint() -> (bytes: UInt64, peak: Int64) {
    var info = task_vm_info_data_t()
    var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
    let capacity = Int(count)
    let status = withUnsafeMutablePointer(to: &info) {
        $0.withMemoryRebound(to: integer_t.self, capacity: capacity) {
            task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
        }
    }
    precondition(status == KERN_SUCCESS)
    return (info.phys_footprint, info.ledger_phys_footprint_peak)
}

func books(_ career: Career) -> [ArchivedGameBook] {
    (career.filmArchive ?? []).compactMap(\.gameBook) + (career.otherPlayoffBooks ?? []).map(\.book)
}

struct LegacyArchivedBox: Codable {
    let data: Data
}

func load(_ path: String) throws -> Career {
    let loaded = try CareerDisk(directory: folder(path)).resume(id)
    precondition(loaded.notice == nil)
    return loaded.career
}

struct OpenResult: Encodable {
    let label: String
    let books: Int
    let openSeconds, readSeconds: Double
    let retainedBefore, retainedAfter: UInt64
    let peakAtOpen: Int64
}

struct WeekResult: Encodable {
    let label: String
    let completedSeasons: Int
    let advanceSeconds, saveSeconds: Double
    let peakThroughWeek, peakThroughSave: Int64
}

struct SaveResult: Encodable {
    let label: String
    let firstSaveSeconds, cachedSaveSeconds: Double
    let rawBookBytes: Int
}

struct CacheWriteResult: Encodable {
    let label: String
    let firstSaveSeconds, cachedSaveSeconds: Double
    let opened, afterFirstSave, afterWeek, afterCachedSave: UInt64
    let peakAfterFirstSave, peakAfterCachedSave: Int64
}

struct CachePageWire: Decodable {
    struct Retired: Decodable {
        let payload: Data
        let expandedSize: Int?
    }

    struct Dynasty: Decodable {
        let pages: [Data]
        let expandedPages: [Int: Int]?
        let vault: Data
        let expandedVault: Int?
        let retiredHistory: Retired
    }

    let version: Int
    let dynasty: Dynasty
}

struct CachePageResult: Encodable {
    let name: String
    let expandedBytes, encodedBytes, originalCapacity, trimmedCapacity: Int
}

func output<Value: Encodable>(_ value: Value) throws {
    print(String(decoding: try JSONEncoder().encode(value), as: UTF8.self))
}

func saveDigest(at location: URL) throws -> SHA256.Digest {
    let file = try FileHandle(forReadingFrom: location)
    defer { try? file.close() }
    var hash = SHA256()
    while let chunk = try file.read(upToCount: 1_048_576), !chunk.isEmpty {
        hash.update(data: chunk)
    }
    return hash.finalize()
}

guard arguments.count >= 2 else { fatalError("Supply a benchmark command") }
switch arguments[1] {
case "stage":
    precondition(arguments.count == 4)
    let source = URL(fileURLWithPath: arguments[2])
    let incoming = try (Data(contentsOf: source) as NSData).decompressed(using: .lzma) as Data
    let disk = CareerDisk(directory: folder(arguments[3]))
    var career = try disk.install(disk.previewImport(incoming))
    career.id = id
    precondition(!books(career).isEmpty)
    try disk.save(career)

case "profile-packed-open":
    precondition(arguments.count == 3)
    try output(profilePackedOpen(arguments[2]))

case "inspect":
    precondition(arguments.count == 4)
    let before = footprint()
    let disk = CareerDisk(directory: folder(arguments[3]))
    let (loaded, openSeconds) = try timed { try autoreleasepool { try disk.resume(id) } }
    precondition(loaded.notice == nil)
    let career = loaded.career
    let opened = withExtendedLifetime((career, disk)) { footprint() }
    let archived = books(career)
    precondition(!archived.isEmpty)
    let indices = [0, archived.count / 2, archived.count - 1]
    let (decoded, readSeconds) = timed { indices.compactMap { archived[$0].read() } }
    precondition(decoded.count == indices.count)
    try output(OpenResult(label: arguments[2], books: archived.count, openSeconds: openSeconds,
                          readSeconds: readSeconds, retainedBefore: before.bytes,
                          retainedAfter: opened.bytes, peakAtOpen: opened.peak))

case "verify":
    precondition(arguments.count == 5)
    let career = try load(arguments[3])
    let directory = folder(arguments[4])
    let writer = CareerDisk(directory: directory)
    let (_, firstSave) = try timed { try writer.save(career) }
    let (_, cachedSave) = try timed { try writer.save(career) }
    let reopened = try load(arguments[4])
    precondition(reopened == career)
    let encoder = PropertyListEncoder()
    encoder.outputFormat = .binary
    let decoder = PropertyListDecoder()
    let archive = try books(career).map { game -> Data in
        let wire = try encoder.encode(game)
        let legacy = try decoder.decode(LegacyArchivedBox.self, from: wire)
        precondition(game.read() == (try? decoder.decode(GameBook.self, from: legacy.data)))
        return legacy.data
    }
    let raw = archive.reduce(0) { $0 + $1.count }
    try encoder.encode(archive).write(to: directory.appendingPathComponent("box-score-wire.plist"))
    try output(SaveResult(label: arguments[2], firstSaveSeconds: firstSave, cachedSaveSeconds: cachedSave,
                          rawBookBytes: raw))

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

case "advance":
    precondition(arguments.count == 4)
    let directory = folder(arguments[3])
    let primary = directory.appendingPathComponent(id.uuidString + ".career")
    let backup = directory.appendingPathComponent(id.uuidString + ".backup")
    let before = try Data(contentsOf: primary)
    let disk = CareerDisk(directory: directory)
    let opened = try autoreleasepool { try disk.resume(id) }
    precondition(opened.notice == nil && opened.career.week == 1)
    var career = opened.career
    let (_, advanceSeconds) = try timed { try autoreleasepool { try career.advanceWeek() } }
    precondition(career.week == 2)
    let afterWeek = withExtendedLifetime(career) { footprint() }
    let (_, saveSeconds) = try timed { try autoreleasepool { try disk.save(career) } }
    let afterSave = withExtendedLifetime(career) { footprint() }
    let backupBytes = try Data(contentsOf: backup)
    precondition(backupBytes == before)
    let saved = try load(arguments[3])
    precondition(saved == career)
    try output(WeekResult(label: arguments[2], completedSeasons: career.history.count,
                          advanceSeconds: advanceSeconds, saveSeconds: saveSeconds,
                          peakThroughWeek: afterWeek.peak, peakThroughSave: afterSave.peak))

case "cache-write":
    precondition(arguments.count == 5)
    let directory = folder(arguments[4])
    let primary = directory.appendingPathComponent(id.uuidString + ".career")
    let backup = directory.appendingPathComponent(id.uuidString + ".backup")
    let writer = CareerDisk(directory: directory)
    var career = try autoreleasepool { try load(arguments[3]) }
    let played = career.history.filter { $0.beforeFirstAppointment != true }.count
    precondition(played == 30 && career.week == 1 && !career.historyArchive.filed.isEmpty)
    let opened = footprint()

    let (_, firstSave) = try timed { try autoreleasepool { try writer.save(career) } }
    let first = withExtendedLifetime((career, writer)) { footprint() }
    let original = try saveDigest(at: primary)

    try autoreleasepool { try career.advanceWeek() }
    precondition(career.week == 2)
    let afterWeek = withExtendedLifetime((career, writer)) { footprint() }
    let (_, cachedSave) = try timed { try autoreleasepool { try writer.save(career) } }
    let cached = withExtendedLifetime((career, writer)) { footprint() }

    let savedDigest = try saveDigest(at: backup)
    precondition(savedDigest == original, "The first primary must become the exact backup")
    let saved = try autoreleasepool { try load(arguments[4]) }
    precondition(saved == career, "The cached write must reopen the whole career")
    try output(CacheWriteResult(label: arguments[2], firstSaveSeconds: firstSave, cachedSaveSeconds: cachedSave,
                                opened: opened.bytes, afterFirstSave: first.bytes, afterWeek: afterWeek.bytes,
                                afterCachedSave: cached.bytes, peakAfterFirstSave: first.peak,
                                peakAfterCachedSave: cached.peak))

case "cache-pages":
    precondition(arguments.count == 3)
    let primary = folder(arguments[2]).appendingPathComponent(id.uuidString + ".career")
    let wire = try PropertyListDecoder().decode(CachePageWire.self, from: Data(contentsOf: primary))
    precondition(wire.version == 8 && wire.dynasty.pages.count == 4)
    let dynasty = wire.dynasty
    var pages = dynasty.pages.enumerated().map { index, data in
        ("players-" + String(index + 1), CareerArchivePage(data, expandedSize: dynasty.expandedPages?[index]))
    }
    pages.append(("completed seasons", CareerArchivePage(dynasty.vault, expandedSize: dynasty.expandedVault)))
    let retired = dynasty.retiredHistory
    pages.append(("retired histories", CareerArchivePage(retired.payload, expandedSize: retired.expandedSize)))

    func capacity(_ data: Data) -> Int {
        data.withUnsafeBytes { raw in raw.baseAddress.map { malloc_size($0) } ?? 0 }
    }

    for (name, page) in pages {
        try autoreleasepool {
            let raw = try page.read()
            let original = CareerArchivePage.storing(raw)
            let trimmed = CareerArchivePage.storing(raw, trimBackingStorage: true)
            precondition(trimmed == original)
            let restored = try trimmed.read()
            precondition(restored == raw)
            let originalCapacity = capacity(original.bytes)
            let trimmedCapacity = capacity(trimmed.bytes)
            precondition(originalCapacity >= original.bytes.count && trimmedCapacity >= trimmed.bytes.count)
            try output(CachePageResult(name: name, expandedBytes: raw.count, encodedBytes: original.bytes.count,
                                       originalCapacity: originalCapacity, trimmedCapacity: trimmedCapacity))
        }
    }

case "recover-archive":
    precondition(arguments.count == 5)
    let expected = try load(arguments[2])
    let restored = try CareerDisk(directory: folder(arguments[3])).resume(id)
    let usesBackup = arguments[4] == "backup"
    precondition((restored.notice != nil) == usesBackup && restored.career == expected)
    print("Verified the complete career from the \(usesBackup ? "backup" : "primary").")

case "compare":
    precondition(arguments.count == 4)
    let first = try load(arguments[2])
    let second = try load(arguments[3])
    precondition(first.week == 2 && first == second)
    print("Verified equal complete next-week careers.")

default:
    fatalError("Use stage, inspect, verify, prepare, advance, recover-archive, compare, cache-write or cache-pages")
}
