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

func primary(_ directory: URL) -> URL {
    directory.appendingPathComponent(id.uuidString).appendingPathExtension("career")
}

func backup(_ directory: URL) -> URL {
    directory.appendingPathComponent(id.uuidString).appendingPathExtension("backup")
}

func resume(_ directory: URL) throws -> Career {
    let saved = try CareerDisk(directory: directory).resume(id)
    precondition(saved.notice == nil)
    return saved.career
}

func identical(_ a: URL, _ b: URL) throws -> Bool {
    try Data(contentsOf: a, options: .mappedIfSafe) == Data(contentsOf: b, options: .mappedIfSafe)
}

struct Sample: Encodable {
    let retainedAtOpen, peakThroughSave: Int64
    let openSeconds, saveSeconds: Double
}

guard arguments.count >= 2 else { fatalError("Supply a benchmark command") }
switch arguments[1] {
case "stage":
    precondition(arguments.count == 4)
    let from = folder(arguments[2])
    let to = folder(arguments[3])
    let career = try resume(from)
    try CareerDisk(directory: to).save(career)
    let restored = try resume(to)
    precondition(restored == career)

case "measure":
    precondition(arguments.count == 4)
    let original = primary(folder(arguments[2]))
    let temporary = folder(arguments[3])
    let files = FileManager.default
    try files.createDirectory(at: temporary, withIntermediateDirectories: true)
    try files.copyItem(at: original, to: primary(temporary))
    let disk = CareerDisk(directory: temporary)
    let before = footprint()
    let (opened, openSeconds) = try timed { try autoreleasepool { try disk.resume(id) } }
    precondition(opened.notice == nil && opened.career.week == 1)
    var career = opened.career
    let afterOpen = withExtendedLifetime(career) { footprint() }
    try autoreleasepool { try career.advanceWeek() }
    precondition(career.week == 2)
    let (_, saveSeconds) = try timed { try autoreleasepool { try disk.save(career) } }
    let afterSave = withExtendedLifetime(career) { footprint() }
    let goodBackup = try identical(original, backup(temporary))
    precondition(goodBackup)
    let saved = try disk.resume(id)
    precondition(saved.notice == nil && saved.career == career)
    let sample = Sample(retainedAtOpen: Int64(afterOpen.bytes) - Int64(before.bytes),
                        peakThroughSave: afterSave.peak, openSeconds: openSeconds, saveSeconds: saveSeconds)
    print(String(decoding: try JSONEncoder().encode(sample), as: UTF8.self))

case "corrupt":
    precondition(arguments.count == 4)
    let original = primary(folder(arguments[2]))
    let temporary = folder(arguments[3])
    let current = primary(temporary)
    let files = FileManager.default
    try files.createDirectory(at: temporary, withIntermediateDirectories: true)
    try files.copyItem(at: original, to: current)
    let disk = CareerDisk(directory: temporary)
    var career = try disk.resume(id).career
    try career.advanceWeek()
    try disk.save(career)
    let date = try current.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
    var damaged = try Data(contentsOf: current)
    damaged.replaceSubrange(0..<8, with: repeatElement(UInt8(0), count: 8))
    try damaged.write(to: current, options: .atomic)
    if let date { try files.setAttributes([.modificationDate: date], ofItemAtPath: current.path) }
    try career.advanceWeek()
    try disk.save(career)
    let goodBackup = try identical(original, backup(temporary))
    precondition(goodBackup, "Same-size damage replaced the previous known-good save")
    try damaged.write(to: current, options: .atomic)
    let recovered = try disk.resume(id)
    let expected = try resume(folder(arguments[2]))
    precondition(recovered.notice != nil && recovered.career == expected)
    print("Recovered the original career after same-size, same-date primary damage.")

case "compare":
    precondition(arguments.count == 4)
    let left = try resume(folder(arguments[2]))
    let right = try resume(folder(arguments[3]))
    precondition(left == right && left.week == 2)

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
