import Darwin
import Foundation

let id = UUID(uuidString: "00000000-0000-4000-8000-000000000445")!
let args = CommandLine.arguments
let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys]

func folder(_ path: String) -> URL {
    URL(fileURLWithPath: path, isDirectory: true)
}

func measure(_ work: () throws -> Void) rethrows -> Double {
    let started = ProcessInfo.processInfo.systemUptime
    try work()
    return ProcessInfo.processInfo.systemUptime - started
}


func footprint() -> (bytes: UInt64, peak: Int64) {
    var info = task_vm_info_data_t()
    var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
    let capacity = Int(count)
    let status = withUnsafeMutablePointer(to: &info) { buffer in
        buffer.withMemoryRebound(to: integer_t.self, capacity: capacity) {
            task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
        }
    }
    precondition(status == KERN_SUCCESS && info.ledger_phys_footprint_peak > 0)
    return (info.phys_footprint, info.ledger_phys_footprint_peak)
}

struct FilmOpenSample: Encodable {
    let label: String
    let years, filmID, clips, archiveBytes: Int
    let retainedBytes: UInt64
    let peakBytes: Int64
    let openSeconds, playbackSeconds: Double
}

struct FilmSaveSample: Encodable {
    let label: String
    let elapsedSeconds: Double
}

struct FilmMigration: Encodable {
    let filmID: Int
    let milliseconds: Double
}

struct VaultEnvelope: Decodable {
    struct Dynasty: Decodable, Equatable {
        let vault: Data?
        let expandedVault: Int?
        let vaultBlocks: SeasonVaultBlocks?
    }
    let dynasty: Dynasty
}

func primary(_ directory: URL) -> URL {
    directory.appendingPathComponent(id.uuidString).appendingPathExtension("career")
}

func vault(_ directory: URL) throws -> VaultEnvelope.Dynasty {
    try PropertyListDecoder().decode(VaultEnvelope.self, from: Data(contentsOf: primary(directory))).dynasty
}

func filmCareer(_ path: String) throws -> Career {
    let opened = try CareerDisk(directory: folder(path)).resume(id)
    precondition(opened.notice == nil)
    return opened.career
}

func emit<Value: Encodable>(_ row: Value) throws {
    print(String(decoding: try JSONEncoder().encode(row), as: UTF8.self))
}

guard args.count >= 2 else { fatalError("Supply a benchmark command") }
switch args[1] {
case "prepare":
    guard (args.count == 4 || args.count == 5), let targetAge = Int(args[3]) else {
        fatalError("Expected prepare DIRECTORY AGE [PREVIOUS_AGE]")
    }
    let previousAge: Int
    if args.count == 5 {
        guard let age = Int(args[4]), age > 0 else { fatalError("Invalid checkpoint age") }
        previousAge = age
    } else {
        previousAge = 0
    }
    guard targetAge > previousAge else { fatalError("The target must follow the checkpoint") }

    let root = folder(args[2])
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
    let disk = CareerDisk(directory: checkpoint, fileCompletedFilm: false)
    try autoreleasepool {
        try disk.save(career)
        let restored = try disk.resume(id)
        guard restored.notice == nil, restored.career == career else {
            fatalError("The saved checkpoint changed the generated career")
        }
    }
    print("Verified season \(targetAge) checkpoint.")

case "migrate":
    precondition(args.count == 3)
    let directory = folder(args[2])
    let trial = CareerDisk(directory: directory)
    let original = try trial.resume(id)
    precondition(original.notice == nil)
    let oldVault = try vault(directory)
    let elapsed = try measure { try autoreleasepool { try trial.save(original.career) } }
    let opened = try trial.resume(id)
    precondition(opened.notice == nil && opened.career == original.career)
    precondition(!opened.career.prospectArchive.filed.isEmpty)
    let clips = opened.career.clubFilmArchive.filter(\.hasFiledPlays)
    precondition(!clips.isEmpty)
    let migratedVault = try vault(directory)
    precondition(migratedVault != oldVault)
    try emit(FilmMigration(filmID: clips[clips.count / 2].id, milliseconds: elapsed * 1000))

case "inspect":
    precondition(args.count == 5)
    let label = args[2]
    let selected = Int(args[4])!
    let start = ProcessInfo.processInfo.systemUptime
    let career = try autoreleasepool { try filmCareer(args[3]) }
    let elapsed = ProcessInfo.processInfo.systemUptime - start
    let (retained, peak) = withExtendedLifetime(career) { footprint() }
    let entry = career.clubFilmArchive.first { $0.id == selected }!
    precondition(entry.hasFiledPlays == (label == "filed"))
    let clipCount = entry.loadPlayback().clips.count
    precondition(clipCount > 0)
    let count = 20
    let playback = measure {
        for _ in 0..<count {
            let loaded = autoreleasepool { entry.loadPlayback() }
            precondition(loaded.clips.count == clipCount)
        }
    }
    let size = try primary(folder(args[3])).resourceValues(forKeys: [.fileSizeKey]).fileSize!
    try emit(FilmOpenSample(label: label, years: career.history.count, filmID: selected, clips: clipCount,
                            archiveBytes: size, retainedBytes: retained, peakBytes: peak,
                            openSeconds: elapsed, playbackSeconds: playback / Double(count)))

case "advance":
    precondition(args.count == 4)
    let label = args[2]
    let directory = folder(args[3])
    let disk = label == "filed" ? CareerDisk(directory: directory)
        : CareerDisk(directory: directory, fileCompletedFilm: false)
    let opened = try disk.resume(id)
    precondition(opened.notice == nil)
    var career = opened.career
    try autoreleasepool { try career.advanceWeek() }
    let elapsed = try measure { try autoreleasepool { try disk.save(career) } }
    if label == "filed" {
        let current = try vault(directory)
        let previous = try backupVault(directory)
        precondition(current == previous)
    }
    try emit(FilmSaveSample(label: label, elapsedSeconds: elapsed))

case "match":
    precondition(args.count == 4)
    let first = try filmCareer(args[2])
    let second = try filmCareer(args[3])
    precondition(first == second)
    precondition(!first.prospectArchive.filed.isEmpty)
    precondition(first.prospectArchive.filed == second.prospectArchive.filed)

default:
    fatalError("Expected prepare, migrate, inspect, advance, or match")
}

func backupVault(_ directory: URL) throws -> VaultEnvelope.Dynasty {
    let backup = primary(directory).deletingPathExtension().appendingPathExtension("backup")
    return try PropertyListDecoder().decode(VaultEnvelope.self, from: Data(contentsOf: backup)).dynasty
}
