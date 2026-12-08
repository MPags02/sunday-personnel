import CryptoKit
import Darwin
import Dispatch
import Foundation

let id = UUID(uuidString: "00000000-0000-4000-8000-000000000443")!

func folder(_ path: String) -> URL { URL(fileURLWithPath: path, isDirectory: true) }

func footprint() -> UInt64 {
    var info = task_vm_info_data_t()
    var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
    let capacity = Int(count)
    let status = withUnsafeMutablePointer(to: &info) {
        $0.withMemoryRebound(to: integer_t.self, capacity: capacity) {
            task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
        }
    }
    precondition(status == KERN_SUCCESS)
    return info.phys_footprint
}

enum BackupTimerProbe {
    static var promotions = 0
}

private final class Samples: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [UInt64] = []

    func add(_ bytes: UInt64) {
        lock.withLock { values.append(bytes) }
    }

    var result: (count: Int, peak: UInt64) {
        lock.withLock { (values.count, values.max() ?? 0) }
    }
}

private struct Measurement: Encodable {
    let arm: String
    let age, samples, promotions: Int
    let originalBytes: Int
    let priorHash, backupHash, careerHash: String
    let peakBytes, beforeSaveBytes, afterSaveBytes: UInt64
    let saveSeconds: Double
}

private func asHex(_ digest: SHA256.Digest) -> String {
    digest.map { String(format: "%02x", $0) }.joined()
}

private func hash(_ url: URL) throws -> String {
    let handle = try FileHandle(forReadingFrom: url)
    defer { try? handle.close() }
    var digest = SHA256()
    while try autoreleasepool(invoking: {
        guard let chunk = try handle.read(upToCount: 1_048_576), !chunk.isEmpty else { return false }
        digest.update(data: chunk)
        return true
    }) {}
    return asHex(digest.finalize())
}

private func measure(directory: URL, age: Int, arm: String) throws {
    let disk = CareerDisk(directory: directory)
    let file = directory.appendingPathComponent(id.uuidString + ".career")
    let backup = directory.appendingPathComponent(id.uuidString + ".backup")
    let originalBytes = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize!
    let priorHash = try hash(file)
    let opened = try autoreleasepool { try disk.resume(id) }
    precondition(opened.notice == nil && opened.career.history.count == age && opened.career.week == 1)
    var next = opened.career
    try autoreleasepool { try next.advanceWeek() }

    let samples = Samples()
    let queue = DispatchQueue(label: "autosave-footprint")
    let timer = DispatchSource.makeTimerSource(queue: queue)
    timer.schedule(deadline: .now(), repeating: .milliseconds(2), leeway: .milliseconds(1))
    timer.setEventHandler { samples.add(footprint()) }
    let before = footprint()
    samples.add(before)
    BackupTimerProbe.promotions = 0
    timer.resume()
    let started = ProcessInfo.processInfo.systemUptime
    try autoreleasepool { try disk.save(next) }
    let elapsed = ProcessInfo.processInfo.systemUptime - started
    let after = footprint()
    samples.add(after)
    timer.cancel()
    queue.sync {}
    let measured = samples.result
    precondition(measured.count >= 3)
    precondition(BackupTimerProbe.promotions == (arm == "streamed" ? 1 : 0))

    let backupHash = try hash(backup)
    precondition(backupHash == priorHash)
    let restored = try disk.resume(id)
    precondition(restored.notice == nil && restored.career == next)
    let encoder = JSONEncoder()
    encoder.outputFormatting = .sortedKeys
    let careerHash = asHex(try SHA256.hash(data: encoder.encode(next)))

    let result = Measurement(arm: arm, age: age, samples: measured.count, promotions: BackupTimerProbe.promotions,
                             originalBytes: originalBytes, priorHash: priorHash, backupHash: backupHash, careerHash: careerHash,
                             peakBytes: measured.peak, beforeSaveBytes: before, afterSaveBytes: after, saveSeconds: elapsed)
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
    guard arguments.count == 5, let age = Int(arguments[3]), ["baseline", "streamed"].contains(arguments[4])
    else { fatalError("Use measure DIRECTORY AGE baseline|streamed.") }
    try measure(directory: folder(arguments[2]), age: age, arm: arguments[4])
default:
    fatalError("Use prepare or measure.")
}
