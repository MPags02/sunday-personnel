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

struct ProspectPage: Codable {
    private let records: Data
    private let checksum: UInt64

    init(_ prospect: Prospect, encoder: PropertyListEncoder) throws {
        records = try encoder.encode(prospect)
        checksum = CareerArchivePage.checksum(of: records)
    }

    func validate() throws {
        guard records.starts(with: Data("bplist00".utf8)),
              checksum == CareerArchivePage.checksum(of: records) else {
            throw CocoaError(.fileReadCorruptFile)
        }
    }

    func read(with decoder: PropertyListDecoder) throws -> Prospect {
        try decoder.decode(Prospect.self, from: records)
    }
}

struct ProspectProbe: Codable {
    var vault: CareerDisk.SeasonVault
    let samplePlayer: Int
    var filedProspects: [Int: ProspectPage]?

    func read(_ player: Int, with decoder: PropertyListDecoder) throws -> Prospect? {
        if let page = filedProspects?[player] { return try page.read(with: decoder) }
        return vault.draftClasses[player]
    }
}

struct ProspectVaultBlock: Codable {
    let bytes: Data
    let expandedSize: Int?

    init(_ probe: ProspectProbe, encoder: PropertyListEncoder) throws {
        let page = CareerArchivePage.storing(try encoder.encode(probe))
        bytes = page.bytes
        expandedSize = page.expandedSize
    }

    func open(with decoder: PropertyListDecoder) throws -> ProspectProbe {
        let raw = try CareerArchivePage(bytes, expandedSize: expandedSize).read()
        let probe = try decoder.decode(ProspectProbe.self, from: raw)
        if let pages = probe.filedProspects {
            for page in pages.values { try page.validate() }
        }
        return probe
    }
}

struct ProspectVaultSample: Encodable {
    let variant: String
    let seasons: Int
    let vaultBytes: Int
    let retainedBytes: UInt64
    let peakFootprint: Int64
    let openSeconds: Double
    let prospectReadSeconds: Double
    let samplePlayer: Int
}

func stageProspects(from source: URL, to destination: URL, age: Int) throws {
    let opened = try CareerDisk(directory: source).resume(id)
    guard opened.notice == nil, opened.career.history.count >= age else {
        fatalError("The original checkpoint could not reopen")
    }
    let career = opened.career
    var live = career
    let stock = CareerDisk.SeasonVault.split(&live)
    let active = career.currentPersonnel()
    let contracts = career.market?.contracts ?? [:]
    let candidates = stock.draftClasses.keys.filter { active[$0] == nil && contracts[$0] == nil }.sorted()
    guard !candidates.isEmpty else { fatalError("Expected past draft files for former players") }
    let samplePlayer = candidates[candidates.count / 2]
    let inline = ProspectProbe(vault: stock, samplePlayer: samplePlayer)
    let plist = PropertyListEncoder()
    plist.outputFormat = .binary
    let decoder = PropertyListDecoder()
    var filed = inline
    var pages: [Int: ProspectPage] = [:]
    for player in candidates {
        guard let prospect = filed.vault.draftClasses.removeValue(forKey: player) else {
            fatalError("Missing former player's scouting file")
        }
        pages[player] = try ProspectPage(prospect, encoder: plist)
    }
    filed.filedProspects = pages

    for (variant, probe) in [("inline", inline), ("filed", filed)] {
        let block = try ProspectVaultBlock(probe, encoder: plist)
        let output = destination.appendingPathComponent(variant + ".plist")
        try plist.encode(block).write(to: output, options: .atomic)
        let reopened = try decoder.decode(ProspectVaultBlock.self, from: Data(contentsOf: output)).open(with: decoder)
        var reconstructed = reopened.vault
        for player in reopened.filedProspects?.keys.sorted() ?? [] {
            guard reconstructed.draftClasses[player] == nil,
                  let prospect = try reopened.read(player, with: decoder), prospect.id == player else {
                fatalError("Incorrect or duplicate filed prospect")
            }
            reconstructed.draftClasses[player] = prospect
        }
        guard reconstructed == stock, reopened.samplePlayer == samplePlayer else {
            fatalError("The prospect layout changed the complete archive")
        }
    }
    print("Season \(age): verified all \(stock.draftClasses.count) draft files, \(candidates.count) without an active player or contract.")
    print("Selected archived prospect \(samplePlayer).")
}

func inspectProspects(_ path: URL, variant: String, age: Int) throws {
    let decoder = PropertyListDecoder()
    let before = footprint()
    let start = ProcessInfo.processInfo.systemUptime
    let size = try path.resourceValues(forKeys: [.fileSizeKey]).fileSize!
    let probe = try autoreleasepool {
        let block = try decoder.decode(ProspectVaultBlock.self, from: Data(contentsOf: path))
        return try block.open(with: decoder)
    }
    let seconds = ProcessInfo.processInfo.systemUptime - start
    let opened = withExtendedLifetime(probe) { footprint() }
    let count = 20
    var reads = 0
    let selected = try measure {
        for _ in 0..<count {
            let prospect = try autoreleasepool { try probe.read(probe.samplePlayer, with: decoder) }
            if prospect?.id == probe.samplePlayer { reads += 1 }
        }
    }
    guard reads == count else { fatalError("The selected scouting file could not reopen") }
    let row = ProspectVaultSample(variant: variant, seasons: age, vaultBytes: size,
                                  retainedBytes: opened.bytes - min(opened.bytes, before.bytes),
                                  peakFootprint: opened.peak, openSeconds: seconds,
                                  prospectReadSeconds: selected / Double(count), samplePlayer: probe.samplePlayer)
    FileHandle.standardOutput.write(try encoder.encode(row))
    FileHandle.standardOutput.write(Data([10]))
}

if args.count == 5 && args[1] == "stage-prospects", let age = Int(args[2]) {
    try stageProspects(from: folder(args[3]), to: folder(args[4]), age: age)
} else if args.count == 5 && args[1] == "inspect-prospects", let age = Int(args[3]) {
    try inspectProspects(URL(fileURLWithPath: args[4]), variant: args[2], age: age)
} else if (args.count == 4 || args.count == 5) && args[1] == "prepare", let targetAge = Int(args[3]) {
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
} else {
    fatalError("Use prepare DIRECTORY TARGET_AGE [PREVIOUS_AGE], stage-prospects YEARS SOURCE OUTPUT or inspect-prospects VARIANT YEARS FILE")
}
