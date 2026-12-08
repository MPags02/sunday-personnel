import Darwin
import Foundation

let id = UUID(uuidString: "00000000-0000-4000-8000-000000000445")!
let args = CommandLine.arguments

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


struct Workload: Codable {
    let playerIDs: [Int]
    let observedPlayers: [Int]
    let selected: Int
    let buyer: Int
}

struct Migration: Codable {
    let workload: Workload
    let movedPlayers: Int
    let elapsedSeconds: Double
}

struct Sample: Encodable {
    let arm: String
    let years, selected, lines, quoteCount, saveBytes: Int
    let retainedBytes: UInt64
    let peakBytes: Int64
    let openSeconds, historySeconds, quoteSeconds: Double
}

struct SaveSample: Encodable {
    let arm: String
    let elapsedSeconds: Double
    let reusedVault: Bool
}

func readCareer(_ directory: URL) throws -> Career {
    let opened = try CareerDisk(directory: directory).resume(id)
    precondition(opened.notice == nil)
    return opened.career
}

func emit<Value: Encodable>(_ row: Value) throws {
    print(String(decoding: try JSONEncoder().encode(row), as: UTF8.self))
}

func loadWorkload(_ path: String) throws -> Workload {
    try JSONDecoder().decode(Migration.self, from: Data(contentsOf: URL(fileURLWithPath: path))).workload
}

func personnel(in career: Career) -> [Int: Athlete] {
    var players = career.currentPersonnel().mapValues(\.player)
    for player in career.market?.freeAgents ?? [] { players[player.id] = player }
    return players
}

func quotes(_ ids: [Int], in career: Career, buyer: Int) -> [Valuation] {
    let players = personnel(in: career)
    return ids.flatMap { id in
        let player = players[id]!
        return [career.evaluation(of: player, for: buyer), career.agentEvaluation(of: player, for: buyer)]
    }
}

func selectWorkload(before: Career, after: Career) -> Workload {
    let active = personnel(in: before)
    let moved = after.medicalArchive.filed.keys.filter { before.medicalArchive.filed[$0] == nil }.sorted()
    let candidates = moved.filter { active[$0] != nil }
    // Cover the ID range so the pool includes newer as well as older veterans.
    let count = min(48, candidates.count)
    precondition(count >= 16)
    let quotes = (0..<count).map { candidates[$0 * candidates.count / count] }
    return Workload(playerIDs: quotes, observedPlayers: Array(moved.prefix(8)),
                    selected: quotes[quotes.count / 2], buyer: after.userClub!)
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
    let directory = folder(args[2])
    let trial = CareerDisk(directory: directory, fileAllCompletedMedical: true)
    let original = try trial.resume(id)
    precondition(original.notice == nil)
    let oldVault = try vault(directory)
    let elapsed = try measure { try autoreleasepool { try trial.save(original.career) } }
    let opened = try trial.resume(id)
    precondition(opened.notice == nil && opened.career == original.career)
    let moved = opened.career.medicalArchive.filed.keys.filter { original.career.medicalArchive.filed[$0] == nil }
    precondition(!moved.isEmpty)
    let migratedVault = try vault(directory)
    precondition(migratedVault != oldVault)
    let workload = selectWorkload(before: original.career, after: opened.career)
    try emit(Migration(workload: workload, movedPlayers: moved.count, elapsedSeconds: elapsed))

case "inspect":
    precondition(args.count == 5)
    let arm = args[2]
    precondition(arm == "control" || arm == "filed")
    let directory = folder(args[3])
    let workload = try loadWorkload(args[4])
    let started = ProcessInfo.processInfo.systemUptime
    let career = try autoreleasepool { try readCareer(directory) }
    let openSeconds = ProcessInfo.processInfo.systemUptime - started
    let (retained, peak) = withExtendedLifetime(career) { footprint() }
    precondition((career.medicalArchive.filed[workload.selected] != nil) == (arm == "filed"))

    let lines = career.medicalHistory(for: workload.selected)
    precondition(!lines.isEmpty)
    let historySeconds = measure {
        for _ in 0..<20 {
            let history = autoreleasepool { career.medicalHistory(for: workload.selected) }
            precondition(history == lines)
        }
    } / 20
    let quoteCount = workload.playerIDs.count * 2
    let quoteSeconds = measure {
        let values = autoreleasepool { quotes(workload.playerIDs, in: career, buyer: workload.buyer) }
        precondition(values.count == quoteCount)
    }
    let size = try primary(directory).resourceValues(forKeys: [.fileSizeKey]).fileSize!
    try emit(Sample(arm: arm, years: career.history.count, selected: workload.selected, lines: lines.count,
                    quoteCount: quoteCount, saveBytes: size, retainedBytes: retained, peakBytes: peak,
                    openSeconds: openSeconds, historySeconds: historySeconds, quoteSeconds: quoteSeconds))

case "advance":
    precondition(args.count == 4)
    let arm = args[2]
    precondition(arm == "control" || arm == "filed")
    let directory = folder(args[3])
    let disk = CareerDisk(directory: directory, fileAllCompletedMedical: arm == "filed")
    let opened = try disk.resume(id)
    precondition(opened.notice == nil)
    var career = opened.career
    let before = try vault(directory)
    try autoreleasepool { try career.advanceWeek() }
    let elapsed = try measure { try autoreleasepool { try disk.save(career) } }
    let after = try vault(directory)
    let reused = before == after
    precondition(reused)
    try emit(SaveSample(arm: arm, elapsedSeconds: elapsed, reusedVault: reused))

case "match":
    precondition(args.count == 5)
    let first = try readCareer(folder(args[2]))
    let second = try readCareer(folder(args[3]))
    let workload = try loadWorkload(args[4])
    precondition(first == second)
    for id in workload.observedPlayers + [workload.selected] {
        precondition(first.medicalHistory(for: id) == second.medicalHistory(for: id))
        precondition(first.medicalArchive.records(for: id) == second.medicalArchive.records(for: id))
    }
    precondition(quotes(workload.playerIDs, in: first, buyer: workload.buyer)
                 == quotes(workload.playerIDs, in: second, buyer: workload.buyer))

default:
    fatalError("Expected prepare, migrate, inspect, advance, or match")
}
