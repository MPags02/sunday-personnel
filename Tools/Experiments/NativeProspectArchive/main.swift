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

struct ProspectOpenSample: Encodable {
    let label: String
    let years: Int
    let player: Int
    let bytes: Int
    let peakBytes: Int64
    let retainedBytes: UInt64
    let openSeconds, selectedSeconds: Double
}

struct ProspectMigration: Encodable {
    let player, drafts, filed: Int
    let seconds: Double
}

struct ProspectWarmSave: Encodable {
    let label: String
    let saveSeconds: Double
}

func primary(_ folder: URL) -> URL {
    folder.appendingPathComponent(id.uuidString).appendingPathExtension("career")
}

func coldOpen(_ path: String) throws -> Career {
    let loaded = try CareerDisk(directory: folder(path)).resume(id)
    precondition(loaded.notice == nil)
    return loaded.career
}

func emit<Value: Encodable>(_ value: Value) throws {
    print(String(decoding: try JSONEncoder().encode(value), as: UTF8.self))
}

guard args.count >= 2 else { fatalError("Provide a benchmark command") }
switch args[1] {
case "prepare":
    guard (args.count == 4 || args.count == 5), let targetAge = Int(args[3]) else {
        fatalError("Expected prepare DIRECTORY AGE [PRIOR_AGE]")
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
    let disk = CareerDisk(directory: checkpoint)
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
    #if FILED_PROSPECTS
    let disk = CareerDisk(directory: folder(args[2]))
    let source = try disk.resume(id)
    precondition(source.notice == nil)
    let seconds = try measure { try autoreleasepool { try disk.save(source.career) } }
    let reopened = try disk.resume(id)
    precondition(reopened.notice == nil && reopened.career == source.career)
    let filed = reopened.career.prospectArchive.filed.keys.sorted()
    precondition(!filed.isEmpty)
    try emit(ProspectMigration(player: filed[filed.count / 2], drafts: source.career.draftArchive?.count ?? 0,
                                filed: filed.count, seconds: seconds))
    #else
    fatalError("Only the prospect-filing review migrates")
    #endif

case "inspect":
    precondition(args.count == 5)
    let player = Int(args[4])!
    let input = folder(args[3])
    let (originalFootprint, _) = footprint()
    let start = ProcessInfo.processInfo.systemUptime
    let career = try autoreleasepool { try coldOpen(args[3]) }
    let elapsed = ProcessInfo.processInfo.systemUptime - start
    let (opened, peak) = withExtendedLifetime(career) { footprint() }
    let selectedSeconds = measure {
        for _ in 0..<20 {
            let file = autoreleasepool { career.collegeFile(for: player) }
            precondition(file?.id == player)
        }
    } / 20
    let size = try primary(input).resourceValues(forKeys: [.fileSizeKey]).fileSize!
    try emit(ProspectOpenSample(label: args[2], years: career.history.count, player: player, bytes: size,
                                peakBytes: peak, retainedBytes: opened - min(opened, originalFootprint),
                                openSeconds: elapsed, selectedSeconds: selectedSeconds))

case "advance":
    precondition(args.count == 4)
    let disk = CareerDisk(directory: folder(args[3]))
    let loaded = try disk.resume(id)
    precondition(loaded.notice == nil)
    var career = loaded.career
    try autoreleasepool { try career.advanceWeek() }
    let seconds = try measure { try autoreleasepool { try disk.save(career) } }
    try emit(ProspectWarmSave(label: args[2], saveSeconds: seconds))

case "match":
    precondition(args.count == 4)
    let left = try coldOpen(args[2])
    let right = try coldOpen(args[3])
    precondition(left == right)

default:
    fatalError("Expected migrate, inspect, advance, or match")
}
