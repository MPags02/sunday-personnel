import Darwin
import Foundation

let id = UUID(uuidString: "00000000-0000-4000-8000-000000000445")!
let args = CommandLine.arguments

func folder(_ path: String) -> URL { URL(fileURLWithPath: path, isDirectory: true) }

func footprint() -> UInt64 {
    var info = task_vm_info_data_t()
    var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
    let capacity = Int(count)
    let status = withUnsafeMutablePointer(to: &info) { buffer in
        buffer.withMemoryRebound(to: integer_t.self, capacity: capacity) {
            task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
        }
    }
    precondition(status == KERN_SUCCESS)
    return info.phys_footprint
}

struct Measurement: Encodable {
    let archiveBytes: Int
    let footprintAfterOpen: UInt64
    let footprintBeforeOpen: UInt64
    let openSeconds: Double
    let warmSaveSeconds: Double
}

if args.count == 4, args[1] == "prepare", let seasons = Int(args[3]), seasons > 0 {
    print("Creating the reference career")
    fflush(stdout)
    var career = autoreleasepool { Career(seed: 64511, id: id) }
    let club = career.openings[1]
    try career.acceptJob(club)
    career.staffOffice?.secureJob = true
    for season in 1...seasons {
        print("Simulating season \(season)")
        fflush(stdout)
        while !career.seasonEnded { try autoreleasepool { try career.advanceWeek() } }
        print("Starting the offseason after season \(season)")
        fflush(stdout)
        try autoreleasepool {
            try career.openRetention()
            try career.openFreeAgency()
        }
        for _ in 1...6 { try autoreleasepool { try career.resolveMarketRound() } }
        try autoreleasepool { try career.beginDraft() }
        while career.market?.phase == .draft {
            guard let choice = career.draft?.board.filter({ $0.teamID == nil }).min(by: {
                ($0.publicRank ?? Int.max, $0.id) < ($1.publicRank ?? Int.max, $1.id)
            }) else { fatalError("No prospect on the board") }
            let cursor = career.draft?.cursor
            try autoreleasepool { try career.chooseProspect(choice.id) }
            if career.market?.phase == .draft && career.draft?.cursor == cursor {
                fatalError("The draft did not advance after the GM selection")
            }
        }
        try autoreleasepool {
            try career.completeCampRoster(for: club)
            try career.startNextSeason()
        }
        print("Completed season \(season)")
        fflush(stdout)
    }
    try autoreleasepool { try CareerDisk(directory: folder(args[2])).save(career) }
} else if args.count == 4, args[1] == "measure" {
    let directory = folder(args[2])
    let disk = CareerDisk(directory: directory)
    let primary = directory.appendingPathComponent(id.uuidString).appendingPathExtension("career")
    let backup = primary.deletingPathExtension().appendingPathExtension("backup")
    let original = URL(fileURLWithPath: args[3])
    let before = footprint()
    let start = ProcessInfo.processInfo.systemUptime
    let opened = try autoreleasepool { try disk.resume(id) }
    let open = ProcessInfo.processInfo.systemUptime - start
    let after = footprint()
    guard opened.notice == nil else { fatalError("The reference primary did not reopen") }
    let archiveBytes = try primary.resourceValues(forKeys: [.fileSizeKey]).fileSize!
    var next = opened.career
    try next.advanceWeek()
    let saveStart = ProcessInfo.processInfo.systemUptime
    try autoreleasepool { try disk.save(next) }
    let save = ProcessInfo.processInfo.systemUptime - saveStart
    let checked = try disk.resume(id)
    guard checked.notice == nil, checked.career == next,
          try Data(contentsOf: backup) == Data(contentsOf: original) else {
        fatalError("The warm save changed the new career or its previous checkpoint")
    }
    let row = Measurement(archiveBytes: archiveBytes, footprintAfterOpen: after, footprintBeforeOpen: before,
                          openSeconds: open, warmSaveSeconds: save)
    print(String(decoding: try JSONEncoder().encode(row), as: UTF8.self))
} else if args.count == 4, args[1] == "verify" {
    let first = try CareerDisk(directory: folder(args[2])).resume(id)
    let second = try CareerDisk(directory: folder(args[3])).resume(id)
    guard first.notice == nil, second.notice == nil, first.career == second.career else {
        fatalError("The two saved careers differ")
    }
    print("Both warmed careers reopened to identical complete game state.")
} else {
    fatalError("Use prepare DIRECTORY SEASONS, measure DIRECTORY ORIGINAL, or verify BASELINE CANDIDATE")
}
